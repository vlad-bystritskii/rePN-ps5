/*
 * Psychonauts для PS5: что выполняется до main игры - журнал, перехват вылетов, пути; и выход из приложения.
 * По образцу PS5_VulkanTemplate (Mihawk, MIT) и pt-ps5.
 */
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <time.h>
#include <ucontext.h>
#include <unistd.h>

#define DATA_DIR "/app0/data"

int sceSystemServiceLoadExec(const char *path, const char *const *argv);
int sceKernelUsleep(uint32_t microseconds);
int sceKernelDebugOutText(int channel, const char *text);
extern void _start(void *parameters, void (*teardown)(void));

/* Адрес в файле символов = адрес из журнала минус base; base - сдвиг загрузки, считается от _start. */
static void crash_handler(int sig, siginfo_t *info, void *context) {
    static volatile sig_atomic_t busy;
    if (busy) _exit(1);
    busy = 1;
    const ucontext_t *uc = (const ucontext_t *)context;
    fprintf(stderr, "[crash] signal %d at %p, rip %p, _start %p\n", sig, info->si_addr, (void *)uc->uc_mcontext.mc_rip, (void *)_start);
    const uintptr_t *frame = (const uintptr_t *)uc->uc_mcontext.mc_rbp;
    const uintptr_t low = (uintptr_t)uc->uc_mcontext.mc_rsp;
    for (int i = 0; i < 48 && (uintptr_t)frame > low && (uintptr_t)frame < low + 0x80000 && !((uintptr_t)frame & 7); i++) {
        fprintf(stderr, "[crash] #%d %p\n", i, (void *)frame[1]);
        if (frame[0] <= (uintptr_t)frame) break;
        frame = (const uintptr_t *)frame[0];
    }
    fflush(stderr);
    (void)sceSystemServiceLoadExec("exit", NULL);
    for (;;) sceKernelUsleep(100000);
}

__attribute__((constructor)) static void ps5_startup(void) {
    mkdir(DATA_DIR, 0777);
    mkdir(DATA_DIR "/shader_cache", 0777);
    /* dup2 приложению запрещён, поэтому меняется сам поток stderr. Прошлый журнал остаётся рядом. */
    rename(DATA_DIR "/psychonauts.log", DATA_DIR "/psychonauts-prev.log");
    FILE *log = fopen(DATA_DIR "/psychonauts.log", "w");
    if (log) {
        setvbuf(log, NULL, _IOLBF, 0);
        stderr = log;
        setenv("PS5_LOG_FILE", "1", 1); /* EGL не уводит stderr в klog */
    } else {
        sceKernelDebugOutText(0, "[psychonauts] cannot write " DATA_DIR "/psychonauts.log\n");
    }
    fprintf(stderr, "[ps5] start, built " __DATE__ " " __TIME__ "\n");

    struct sigaction action = {0};
    action.sa_sigaction = crash_handler;
    action.sa_flags = SA_SIGINFO;
    const int signals[] = {SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT, SIGSYS};
    for (unsigned i = 0; i < sizeof(signals) / sizeof(signals[0]); i++) sigaction(signals[i], &action, NULL);

    /* Приложение видит только свою папку: /app0 = /data/homebrew/<TITLE_ID> */
    setenv("HOME", "/app0/game", 1);
    setenv("RECOMP_GAME_DIR", "/app0/game", 0);
    setenv("RECOMP_SKIP_LAUNCHER", "1", 0);
    setenv("SDL_PS5_RESOLUTION", "1080", 0);
    setenv("MESA_SHADER_CACHE_DIR", DATA_DIR "/shader_cache", 0);
    setenv("ALSOFT_DRIVERS", "sdl2", 0);
}

/* Вернуться из _start или вызвать exit() нельзя: консоль сочтёт это вылетом. Закрывает приложение оболочка. */
void catchReturnFromMain(int status) {
    fprintf(stderr, "[ps5] exit status %d\n", status);
    fflush(NULL);
    (void)sceSystemServiceLoadExec("exit", NULL);
    for (;;) sceKernelUsleep(100000);
}

/* SDL_GetBasePath из ps5-payload-dev спрашивает argv у загрузчика payload, которого здесь нет. */
const char **getargv(void) {
    static const char *argv[] = {"/app0/eboot.bin", NULL};
    return argv;
}
