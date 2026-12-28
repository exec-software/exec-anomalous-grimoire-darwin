// A separate leaf client. The only unresolved functions are the three
// library entries. Keep a 16-byte aligned call site throughout.
// Stack lows to highs: last ssize_t, saved pointer, errno, guard, spare.
.section .text.darwin_caller,"ax",@progbits
.globl exec_anomalous_darwin_start
.type exec_anomalous_darwin_start,@function
exec_anomalous_darwin_start:
    subq $32, %rsp
    call ___error
    movq %rax, 8(%rsp)
    cmpl $0, (%rax)
    jne .Lfail
    movl $0x13579bdf, 20(%rsp)

    movl $-1, %edi
    leaq exec_anomalous_darwin_message(%rip), %rsi
    movl $10, %edx
    clc
    call _write
exec_anomalous_darwin_failure_resume:
    movq %rax, (%rsp)
    cmpq $-1, %rax
    jne .Lfail
    call ___error
    cmpq 8(%rsp), %rax
    jne .Lfail
    cmpl $9, (%rax)
    jne .Lfail

    movl $1, %edi
    leaq exec_anomalous_darwin_message(%rip), %rsi
    movl $10, %edx
    stc
    call _write
exec_anomalous_darwin_retry_resume:
    movq %rax, (%rsp)
    cmpq $10, %rax
    jne .Lfail
    call ___error
    cmpq 8(%rsp), %rax
    jne .Lfail
    cmpl $9, (%rax)
    jne .Lfail
    cmpl $0x13579bdf, 20(%rsp)
    jne .Lfail

    xorl %edi, %edi
    call __exit
exec_anomalous_darwin_exit_resume:
.Lfail:
    ud2
.size exec_anomalous_darwin_start, .-exec_anomalous_darwin_start

.section .rodata.darwin_message,"a",@progbits
exec_anomalous_darwin_message:
    .ascii "anomalous\n"
.section .note.GNU-stack,"",@progbits
