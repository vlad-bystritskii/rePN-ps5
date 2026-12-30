/* HD textures from a mod: <game dir>/mods/textures/<original path>.dds replaces the game's texture of that path.
 * The game loads its own texture first (from a level pack or a loose file); the replacement then goes into the same GL
 * texture. The engine keeps the original size, so nothing that is laid out by texture size moves.
 * No folder - nothing happens. */
#include <ctype.h>
#include <dirent.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>

#include "cpu.h"
#include "memory.h"
#include "texmod.h"

typedef struct { uint32_t hash; char* key; char* path; } TexEntry;
static TexEntry* g_tab;
static uint32_t g_cap, g_count;
static pthread_once_t g_once = PTHREAD_ONCE_INIT;
static uint32_t g_done, g_failed;
static uint64_t g_bytes;

static uint32_t hash_str(const char* s) {
    uint32_t h = 2166136261u;
    while (*s) h = (h ^ (uint8_t)*s++) * 16777619u;
    return h ? h : 1u;
}

/* "WorkResource\Textures\UI\x.tga" -> "ui/x" */
static bool make_key(const char* name, char* out, size_t sz) {
    size_t n = 0;
    for (; *name; name++) {
        char ch = *name == '\\' ? '/' : (char)tolower((unsigned char)*name);
        if (ch == '/' && (n == 0 || out[n - 1] == '/')) continue;
        if (n + 1 >= sz) return false;
        out[n++] = ch;
    }
    out[n] = '\0';
    char* p = out;
    if (!strncmp(p, "workresource/", 13)) p += 13;
    if (!strncmp(p, "textures/", 9)) p += 9;
    char* dot = strrchr(p, '.');
    if (dot && !strchr(dot, '/')) *dot = '\0';
    memmove(out, p, strlen(p) + 1);
    return out[0] != '\0';
}

static void add_entry(const char* key, const char* path) {
    if ((g_count + 1u) * 2u > g_cap) {
        uint32_t cap = g_cap ? g_cap * 2u : 4096u;
        TexEntry* tab = calloc(cap, sizeof(*tab));
        if (!tab) return;
        for (uint32_t i = 0; i < g_cap; i++) {
            if (!g_tab[i].key) continue;
            uint32_t s = g_tab[i].hash & (cap - 1u);
            while (tab[s].key) s = (s + 1u) & (cap - 1u);
            tab[s] = g_tab[i];
        }
        free(g_tab);
        g_tab = tab; g_cap = cap;
    }
    uint32_t h = hash_str(key), s = h & (g_cap - 1u);
    for (; g_tab[s].key; s = (s + 1u) & (g_cap - 1u))
        if (g_tab[s].hash == h && !strcmp(g_tab[s].key, key)) return;
    char* k = strdup(key); char* p = strdup(path);
    if (!k || !p) { free(k); free(p); return; }
    g_tab[s] = (TexEntry){ h, k, p };
    g_count++;
}

static void scan_dir(const char* dir, size_t root_len, int depth) {
    DIR* d = depth < 12 ? opendir(dir) : NULL;
    if (!d) return;
    struct dirent* e;
    while ((e = readdir(d))) {
        if (e->d_name[0] == '.') continue;
        char path[1024], key[512];
        struct stat st;
        if ((size_t)snprintf(path, sizeof(path), "%s/%s", dir, e->d_name) >= sizeof(path) || stat(path, &st) != 0) continue;
        size_t len = strlen(e->d_name);
        if (S_ISDIR(st.st_mode)) scan_dir(path, root_len, depth + 1);
        else if (len > 4 && !strcasecmp(e->d_name + len - 4, ".dds") && make_key(path + root_len + 1, key, sizeof(key))) add_entry(key, path);
    }
    closedir(d);
}

static void scan_once(void) {
    char root[1024];
    snprintf(root, sizeof(root), "%s/mods/textures", recomp_get_game_dir());
    scan_dir(root, strlen(root), 0);
    if (g_count) fprintf(stderr, "[texmod] %u replacement textures in %s\n", g_count, root);
}

static const char* find_path(const char* name) {
    char key[512];
    if (!g_cap || !make_key(name, key, sizeof(key))) return NULL;
    uint32_t h = hash_str(key);
    for (uint32_t s = h & (g_cap - 1u); g_tab[s].key; s = (s + 1u) & (g_cap - 1u))
        if (g_tab[s].hash == h && !strcmp(g_tab[s].key, key)) return g_tab[s].path;
    return NULL;
}

static uint32_t rd32(const uint8_t* p) { uint32_t v; memcpy(&v, p, 4); return v; }

/* Fills `out` from a .dds in memory; false: a kind of file this cannot use. Every level is checked against the size. */
static bool parse_dds(const uint8_t* b, size_t size, RecompTexImage* out) {
    if (size < 128 || memcmp(b, "DDS ", 4) || rd32(b + 4) != 124u) return false;
    uint32_t h = rd32(b + 12), w = rd32(b + 16), mips = rd32(b + 28), pf = rd32(b + 80), bits = rd32(b + 88);
    size_t off = 128, block = 0;
    memset(out, 0, sizeof(*out));
    if (!w || !h || w > 8192u || h > 8192u || (rd32(b + 112) & 0x200200u)) return false; /* cube map, volume */
    if (pf & 4u) {
        const uint8_t* cc = b + 84;
        if (!memcmp(cc, "DXT1", 4)) { out->format = RECOMP_TEX_BC1; block = 8; }
        else if (!memcmp(cc, "DXT3", 4)) { out->format = RECOMP_TEX_BC2; block = 16; }
        else if (!memcmp(cc, "DXT5", 4)) { out->format = RECOMP_TEX_BC3; block = 16; }
        else if (!memcmp(cc, "DX10", 4) && size >= 148) {
            off = 148;
            switch (rd32(b + 128)) {
                case 71: case 72: out->format = RECOMP_TEX_BC1; block = 8; break;
                case 74: case 75: out->format = RECOMP_TEX_BC2; block = 16; break;
                case 77: case 78: out->format = RECOMP_TEX_BC3; block = 16; break;
                case 98: case 99: out->format = RECOMP_TEX_BC7; block = 16; break;
                case 87: case 91: out->format = RECOMP_TEX_BGRA8; break;
                case 28: case 29: out->format = RECOMP_TEX_RGBA8; break;
                default: return false;
            }
        } else return false;
    } else if (bits == 32u && rd32(b + 92) == 0xFF0000u) { out->format = RECOMP_TEX_BGRA8; out->opaque = !(pf & 1u); }
    else if (bits == 32u && rd32(b + 92) == 0xFFu) { out->format = RECOMP_TEX_RGBA8; out->opaque = !(pf & 1u); }
    else return false;
    if (!mips) mips = 1;
    for (uint32_t i = 0; i < mips && i < RECOMP_TEX_MAX_LEVELS; i++) {
        size_t n = block ? (size_t)((w + 3u) / 4u) * ((h + 3u) / 4u) * block : (size_t)w * h * 4u;
        if (n > size - off) break;
        out->level[i] = (RecompTexLevel){ w, h, (uint32_t)n, b + off };
        out->levels = i + 1u;
        off += n;
        if (w == 1u && h == 1u) break;
        w = w > 1u ? w / 2u : 1u; h = h > 1u ? h / 2u : 1u;
    }
    return out->levels > 0;
}

static void replace_texture(CPUContext* ctx, const char* name) {
    const char* path = find_path(name);
    if (!path) return;
    uint8_t* buf = NULL;
    long size = 0;
    bool ok = false;
    FILE* f = fopen(path, "rb");
    if (f) {
        if (fseek(f, 0, SEEK_END) == 0 && (size = ftell(f)) > 0 && size < (256l << 20) && fseek(f, 0, SEEK_SET) == 0 &&
            (buf = malloc((size_t)size)) && fread(buf, 1, (size_t)size, f) == (size_t)size) {
            RecompTexImage img;
            ok = parse_dds(buf, (size_t)size, &img) && recomp_gl_replace_captured(ctx, &img);
        }
        fclose(f);
    }
    free(buf);
    if (ok) { g_done++; g_bytes += (uint64_t)size; }
    else if (g_failed++ < 20u) fprintf(stderr, "[texmod] not used: %s\n", path);
    if (ok && (g_done == 1u || g_done % 250u == 0u))
        fprintf(stderr, "[texmod] %u loaded, %u MB read, last %s\n", g_done, (unsigned)(g_bytes >> 20), path);
}

static const char* guest_str(uint32_t p) { return p ? (const char*)(g_mem_base + p) : NULL; }
static uint32_t guest_u32(uint32_t p) { uint32_t v; memcpy(&v, g_mem_base + p, 4); return v; }

/* EGameTexture: +0x0C name, +0x10 animation (such textures have several frames under one name; left alone). */

/* EGameTexture::ReadFromPackFile(EFileReader&) */
void __real_fn_083fd216(CPUContext* ctx, uint8_t* guest_memory);
void __wrap_fn_083fd216(CPUContext* ctx, uint8_t* guest_memory) {
    uint32_t tex = guest_u32(ctx->esp + 4u);
    pthread_once(&g_once, scan_once);
    if (!g_count) { __real_fn_083fd216(ctx, guest_memory); return; }
    recomp_gl_capture_begin();
    __real_fn_083fd216(ctx, guest_memory);
    const char* name = guest_str(guest_u32(tex + 0x0Cu));
    if (name && !guest_u32(tex + 0x10u)) replace_texture(ctx, name);
    recomp_gl_capture_end();
}

/* EGameTextureManager::LoadGameTexture(char const*, EGameTexture*) */
void __real_fn_08485136(CPUContext* ctx, uint8_t* guest_memory);
void __wrap_fn_08485136(CPUContext* ctx, uint8_t* guest_memory) {
    uint32_t name32 = guest_u32(ctx->esp + 8u), tex = guest_u32(ctx->esp + 12u);
    pthread_once(&g_once, scan_once);
    if (!g_count) { __real_fn_08485136(ctx, guest_memory); return; }
    char name[512];
    snprintf(name, sizeof(name), "%s", name32 ? guest_str(name32) : "");
    recomp_gl_capture_begin();
    __real_fn_08485136(ctx, guest_memory);
    if (name[0] && tex && !guest_u32(tex + 0x10u)) replace_texture(ctx, name);
    recomp_gl_capture_end();
}
