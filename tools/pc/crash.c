/* Перехват вылета для проверок на ПК (LD_PRELOAD): печатает адрес, регистры и стек. Имена: addr2line -f -e psychonauts_recomp <смещение>. */
#define _GNU_SOURCE
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <ucontext.h>
#include <execinfo.h>
#include <dlfcn.h>
static char st[1<<17];
static void h(int s, siginfo_t*i, void*u){ ucontext_t*c=u; greg_t*g=c->uc_mcontext.gregs; char b[600];
 Dl_info d={0}; dladdr((void*)g[REG_RIP],&d);
 int n=snprintf(b,600,"[crash] sig %d addr %p rip %llx base %p (%s) rsp %llx rax %llx rbx %llx rcx %llx rdx %llx rsi %llx rdi %llx r14 %llx r15 %llx\n",s,i->si_addr,g[REG_RIP],d.dli_fbase,d.dli_fname?d.dli_fname:"?",g[REG_RSP],g[REG_RAX],g[REG_RBX],g[REG_RCX],g[REG_RDX],g[REG_RSI],g[REG_RDI],g[REG_R14],g[REG_R15]); write(2,b,n);
 void*a[60]; n=backtrace(a,60); backtrace_symbols_fd(a,n,2); _exit(139);}
__attribute__((constructor)) static void init(void){ void*a[2]; backtrace(a,2); stack_t ss={.ss_sp=st,.ss_size=sizeof st}; sigaltstack(&ss,0); struct sigaction sa={0}; sa.sa_sigaction=h; sa.sa_flags=SA_SIGINFO|SA_ONSTACK; sigaction(SIGSEGV,&sa,0); sigaction(SIGBUS,&sa,0); sigaction(SIGABRT,&sa,0); sigaction(SIGFPE,&sa,0); sigaction(SIGILL,&sa,0);}
