// Linux harness for the three digest-checked Mach-O images in check-main.
// Run only the linked shim and its two private initializers. Supply test
// code at the main and exit-stub offsets so no Darwin trap can execute.
.text
.globl _start
_start:
    // The Linux process stack supplies known, distinct 64-bit vectors.
    movq (%rsp), %rdi
    leaq 8(%rsp), %rsi
    leaq 16(%rsp,%rdi,8), %rdx
    movq $0, -8(%rsp)
    leaq .Lreply(%rip), %r12
    leaq .Lbindings(%rip), %r13
.Lentry:
    .incbin "consumer.macho", 0x3c0, 0x3ff - 0x3c0
    // main sees the original stack above 32 reserved bytes and its return PC.
    cmpq 40(%rsp), %rdi
    jne .Lfail
    leaq 48(%rsp), %rax
    cmpq %rax, %rsi
    jne .Lfail
    leaq 56(%rsp,%rdi,8), %rax
    cmpq %rax, %rdx
    jne .Lfail
    orq %r12, %r13
    jne .Lfail
    movl $42, %eax
    ret
    .org .Lentry + (0x428 - 0x3c0), 0xcc
    cmpl $42, %edi
    jne .Lfail
    xorl %edi, %edi
    jmp .Lexit
.Lfail:
    movl $1, %edi
.Lexit:
    movl $60, %eax
    syscall
    ud2

.Lbindings:
    .incbin "libanomalous_darwin.dylib", 0x3bf, 0x3e2 - 0x3bf
.Lreply:
    // Include the stamp at 0x3b0. Apply its one rebase at offset 0x1000.
    .incbin "libanomalous_reply.dylib", 0x386, 0x3b8 - 0x386
    .org .Lreply + (0x1000 - 0x386)
    .quad .Lreply + (0x3b0 - 0x386)
.section .note.GNU-stack,"",@progbits
