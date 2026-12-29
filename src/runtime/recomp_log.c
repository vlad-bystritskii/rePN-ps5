#include "runtime/recomp_log.h"

#ifdef __SWITCH__
void recomp_log_open(const char* dir) { (void)dir; }
void recomp_log_send_start(void) {}
void recomp_log_finish(int max_ms) { (void)max_ms; }
#else
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

#define KEEP_LOGS 20
#define DEFAULT_PORT 18194

static char g_dir[512], g_name[64];
static struct sockaddr_in g_server;
static atomic_long g_sent;
static atomic_int g_live;

static void log_path(char* out, size_t size, const char* name) { snprintf(out, size, "%s/%s", g_dir, name); }

static long file_size(const char* path) {
    struct stat st;
    return stat(path, &st) == 0 ? (long)st.st_size : -1;
}

/* "20261229-162244.log", or "20261229-162244.sent.log" once the PC has the whole file */
static int by_name(const void* a, const void* b) { return strcmp((const char*)a, (const char*)b); }

static int list_logs(char names[][64], int max) {
    int n = 0;
    DIR* d = opendir(g_dir);
    if (!d) return 0;
    for (struct dirent* e; n < max && (e = readdir(d));) {
        size_t len = strlen(e->d_name);
        if (len < 5 || len >= 64 || e->d_name[0] < '0' || e->d_name[0] > '9' || strcmp(e->d_name + len - 4, ".log")) continue;
        strcpy(names[n++], e->d_name);
    }
    closedir(d);
    qsort(names, (size_t)n, 64, by_name);
    return n;
}

void recomp_log_open(const char* dir) {
    static char names[256][64];
    char path[600];
    snprintf(g_dir, sizeof(g_dir), "%s", dir);
    mkdir(g_dir, 0777);
    int n = list_logs(names, 256);
    for (int i = 0; i < n - (KEEP_LOGS - 1); i++) { log_path(path, sizeof(path), names[i]); remove(path); }
    time_t now = time(NULL);
    struct tm tm;
    localtime_r(&now, &tm);
    strftime(g_name, sizeof(g_name), "%Y%m%d-%H%M%S.log", &tm);
    log_path(path, sizeof(path), g_name);
#ifdef __PROSPERO__
    /* a title may not call dup2, so the stream itself is replaced */
    FILE* f = fopen(path, "w");
    if (f) stderr = f;
#else
    FILE* f = freopen(path, "w", stderr);
#endif
    if (!f) { g_name[0] = 0; return; }
    setvbuf(stderr, NULL, _IOLBF, 0);
}

static bool send_all(int s, const char* p, size_t n) {
    while (n) {
        ssize_t k = send(s, p, n, MSG_NOSIGNAL);
        if (k <= 0) return false;
        p += k; n -= (size_t)k;
    }
    return true;
}

static int server_connect(const char* name, long size) {
    int s = socket(AF_INET, SOCK_STREAM, 0);
    if (s < 0) return -1;
    struct timeval tv = {5, 0};
    setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    char head[128];
    int n = snprintf(head, sizeof(head), "rePN-log 1 %s %ld\n", name, size);
    if (connect(s, (struct sockaddr*)&g_server, sizeof(g_server)) != 0 || !send_all(s, head, (size_t)n)) {
        int e = errno;
        close(s);
        errno = e;
        return -1;
    }
    return s;
}

/* A finished log: known size, and the PC answers "OK" when it has all of it. */
static bool send_old(const char* name) {
    char path[600], done[600], buf[16384], reply[2] = {0};
    log_path(path, sizeof(path), name);
    long left = file_size(path);
    FILE* f = left >= 0 ? fopen(path, "rb") : NULL;
    if (!f) return false;
    int s = server_connect(name, left);
    bool ok = s >= 0;
    while (ok && left > 0) {
        size_t n = fread(buf, 1, left < (long)sizeof(buf) ? (size_t)left : sizeof(buf), f);
        ok = n > 0 && send_all(s, buf, n);
        left -= (long)n;
    }
    fclose(f);
    ok = ok && recv(s, reply, 2, MSG_WAITALL) == 2 && !memcmp(reply, "OK", 2);
    if (s >= 0) close(s);
    if (!ok) return false;
    log_path(done, sizeof(done), name);
    strcpy(done + strlen(done) - 4, ".sent.log");
    rename(path, done);
    return true;
}

static void* sender(void* unused) {
    (void)unused;
    static char names[256][64];
    char path[600], buf[16384];
    log_path(path, sizeof(path), g_name);
    bool told = false;
    for (;; sleep(10)) {
        int s = server_connect(g_name, -1);
        if (s < 0) {
            if (!told) fprintf(stderr, "[log] the PC does not answer (errno %d), will keep trying\n", errno);
            told = true;
            continue;
        }
        fprintf(stderr, "[log] sending to the PC\n");
        told = false;
        FILE* f = fopen(path, "rb"); /* from the start: the PC replaces what it had of this launch */
        atomic_store(&g_sent, 0);
        atomic_store(&g_live, 1);
        bool ok = f != NULL, old_done = false;
        while (ok) {
            size_t n = fread(buf, 1, sizeof(buf), f);
            if (n) {
                ok = send_all(s, buf, n);
                if (ok) atomic_fetch_add(&g_sent, (long)n);
                continue;
            }
            clearerr(f);
            if (!old_done) { /* launches that ended in a crash, or while the PC was off */
                old_done = true;
                int count = list_logs(names, 256), sent = 0;
                for (int i = 0; i < count; i++) {
                    if (strstr(names[i], ".sent.") || !strcmp(names[i], g_name)) continue;
                    if (!send_old(names[i])) break;
                    sent++;
                }
                if (sent) fprintf(stderr, "[log] %d earlier logs delivered\n", sent);
            }
            usleep(100000);
        }
        atomic_store(&g_live, 0);
        if (f) fclose(f);
        close(s);
    }
    return NULL;
}

void recomp_log_send_start(void) {
    if (!g_name[0]) return;
    char text[64] = "";
    const char* env = getenv("RECOMP_LOG_SERVER");
    if (env) {
        snprintf(text, sizeof(text), "%s", env);
    } else {
        char path[600];
        log_path(path, sizeof(path), "../log-server.txt");
        FILE* f = fopen(path, "r");
        if (!f) return;
        if (!fgets(text, sizeof(text), f)) text[0] = 0;
        fclose(f);
    }
    text[strcspn(text, " \t\r\n")] = 0;
    int port = DEFAULT_PORT;
    char* colon = strchr(text, ':');
    if (colon) { *colon = 0; port = atoi(colon + 1); }
    memset(&g_server, 0, sizeof(g_server));
    g_server.sin_family = AF_INET;
    g_server.sin_port = htons((uint16_t)port);
    if (inet_pton(AF_INET, text, &g_server.sin_addr) != 1 || port <= 0 || port > 65535) {
        fprintf(stderr, "[log] log-server.txt: expected an address like 192.168.1.5\n");
        return;
    }
    pthread_t t;
    if (pthread_create(&t, NULL, sender, NULL) == 0) pthread_detach(t);
}

void recomp_log_finish(int max_ms) {
    fflush(stderr);
    if (!atomic_load(&g_live)) return;
    char path[600];
    log_path(path, sizeof(path), g_name);
    long size = file_size(path);
    for (int t = 0; t < max_ms && atomic_load(&g_live) && atomic_load(&g_sent) < size; t += 20) usleep(20000);
}
#endif
