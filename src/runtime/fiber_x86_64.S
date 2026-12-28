/* Переключение стеков для x86-64 (Linux и PS5) вместо swapcontext: без системных вызовов и без зависимости от libc консоли.
 * void recomp_x86_64_fiber_swap(void** save_sp, void* load_sp) */
    .text
    .p2align 4
    .globl recomp_x86_64_fiber_swap
    .type recomp_x86_64_fiber_swap, @function
recomp_x86_64_fiber_swap:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    stmxcsr (%rsp)
    fnstcw 4(%rsp)
    movq %rsp, (%rdi)
    movq %rsi, %rsp
    ldmxcsr (%rsp)
    fldcw 4(%rsp)
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size recomp_x86_64_fiber_swap, .-recomp_x86_64_fiber_swap
    .section .note.GNU-stack,"",@progbits
