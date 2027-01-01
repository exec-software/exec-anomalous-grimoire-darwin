// The kernel supplies the two initializer addresses in dependency order.
// Each initializer runs with a return address below the shim's 32 bytes.
// Private contract for these two initializers only. Keep RDI, RSI and RDX
// live for the call to main, even though C normally allows clobbering them.
#define REPLY_READY 0x7265706c79000001
#define BOTH_READY  0x626f756e64000002

.text
#if defined(REPLY_INIT)
.private_extern _exec_anomalous_reply_init
_exec_anomalous_reply_init:
    cmpq $0, 32(%rsp)
    jne Lfailed
    movq Lpointer(%rip), %rax
    leaq Lstamp(%rip), %rcx
    cmpq %rcx, %rax
    jne Lfailed
    movq (%rax), %rax
    movq %rax, 32(%rsp)
    ret
Lfailed:
    ud2

.section __TEXT,__const
.p2align 3
Lstamp:
    .quad REPLY_READY

.section __DATA_CONST,__const
.p2align 3
Lpointer:
    .quad Lstamp

.section __DATA,__mod_init_func,mod_init_funcs
.p2align 3
    .quad _exec_anomalous_reply_init

#elif defined(BINDINGS_INIT)
.private_extern _exec_anomalous_bindings_init
_exec_anomalous_bindings_init:
    movabsq $REPLY_READY, %rax
    cmpq %rax, 32(%rsp)
    jne Lfailed
    movabsq $BOTH_READY, %rax
    movq %rax, 32(%rsp)
    ret
Lfailed:
    ud2

.section __DATA,__mod_init_func,mod_init_funcs
.p2align 3
    .quad _exec_anomalous_bindings_init

#else
.globl _exec_anomalous_darwin_start
_exec_anomalous_darwin_start:
    subq $32, %rsp
    movl $0x13579bdf, 20(%rsp)
    cmpq $0, 24(%rsp)
    jne Lfailed
    callq *%r12
    callq *%r13
    movabsq $BOTH_READY, %rax
    cmpq %rax, 24(%rsp)
    jne Lfailed
    xorl %r12d, %r12d
    xorl %r13d, %r13d
#ifdef DARWIN_MAIN
    // The process launch supplies argc, argv and envp in EDI, RSI and RDX.
    // main(void) ignores them. Both forms return status in EAX.
    callq _main
    movl %eax, %edi
    callq __exit
#else
    callq _darwin_consumer
#endif
Lfailed:
    ud2
#endif
