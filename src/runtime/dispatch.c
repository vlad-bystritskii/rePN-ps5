#include "runtime/cpu.h"
#include "runtime/memory.h"
#include <stdio.h>

/* recomp_icall and recomp_tailcall are implemented directly in recomp_dispatch.c
 * so recomp_lookup() is inlined with zero cross-TU call overhead. */
uint64_t g_recomp_icall_count = 0;

void recomp_int3(CPUContext* ctx, uint32_t addr) {
    fprintf(stderr, "[recomp] Guest hit int3 at 0x%08x (continuing)\n", addr);
    /* EErrorManager::ErrorMessage: the game is about to exit(-1). Show its
     * message (local buffer at ebp-0x424) and the guest call chain. */
    if (addr == 0x081da139) {
        uint32_t bp = ctx->ebp;
        fprintf(stderr, "[fatal] ");
        for (uint32_t i = 0; i < 0x400; i++) {
            char c = (char)mem_r8(bp - 0x424 + i);
            if (!c) break;
            fputc(c, stderr);
        }
        fprintf(stderr, "\n[fatal] calls:");
        for (int i = 0; i < 24 && bp >= 0x10000 && bp < 0xfffffff0u; i++) {
            uint32_t next = mem_r32(bp);
            fprintf(stderr, " %08x", mem_r32(bp + 4));
            if (next <= bp) break;
            bp = next;
        }
        fprintf(stderr, "\n");
        fflush(stderr);
    }
}
