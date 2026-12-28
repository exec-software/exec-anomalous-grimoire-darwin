// Linux host test. Link only the Ny result function. The sole system call
// below exits this test process. Never execute the Darwin bindings on Linux.
.text
.globl _start
_start:
    # Reserve a 4-byte errno slot and two adjacent 32-bit canaries.
    subq $16,%rsp
    movl $0x1234,0(%rsp)
    movl $0x8877,4(%rsp)
    movl $0x9977,8(%rsp)
    leaq 4(%rsp),%rdx
    movabs $0x10000000b,%rdi
    xor %esi,%esi
    call anomalous_darwin_system__exec_anomalous_darwin_write_result
    movabs $0x10000000b,%rdi
    cmp %rdi,%rax
    jne .Lfail
    cmpl $0x8877,4(%rsp)
    jne .Lfail
    leaq 4(%rsp),%rdx
    mov $9,%edi
    mov $1,%esi
    call anomalous_darwin_system__exec_anomalous_darwin_write_result
    cmpq $-1,%rax
    jne .Lfail
    cmpl $9,4(%rsp)
    jne .Lfail
    leaq 4(%rsp),%rdx
    mov $10,%edi
    xor %esi,%esi
    call anomalous_darwin_system__exec_anomalous_darwin_write_result
    cmpq $10,%rax
    jne .Lfail
    cmpl $9,4(%rsp)
    jne .Lfail
    cmpl $0x1234,0(%rsp)
    jne .Lfail
    cmpl $0x9977,8(%rsp)
    jne .Lfail
    xor %edi,%edi
    jmp .Lexit
.Lfail:
    mov $1,%edi
.Lexit:
    mov $60,%eax
    syscall
    ud2
.section .note.GNU-stack,"",@progbits
