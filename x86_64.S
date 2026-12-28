// Apple x86-64 external spellings. Raw BSD replies use carry. No host calls.
// The static link supplies the first thread's own four-byte errno location.
.section .text.darwin_write,"ax",@progbits
.globl _write
.type _write,@function
_write:
    movl %edi, %edi
    // The bounded veil checks all six arguments. MOV preserves incoming CF.
    movl $0, %r8d
    movl %r8d, %r9d
    movl %r8d, %r10d
    movl $0x02000004, %eax
    syscall
    setc %sil
    movzbl %sil, %esi
    movq %rax, %rdi
    movabsq $exec_anomalous_darwin_errno_slot, %rdx
    // Preserve the caller's stack alignment and original return address.
    jmp anomalous_darwin_system__exec_anomalous_darwin_write_result
.size _write, .-_write

.section .text.darwin_exit,"ax",@progbits
.globl __exit
.type __exit,@function
__exit:
    movl %edi, %edi
    xorl %esi, %esi
    xorl %edx, %edx
    xorl %r8d, %r8d
    xorl %r9d, %r9d
    xorl %r10d, %r10d
    movl $0x02000001, %eax
    syscall
    ud2
.size __exit, .-__exit

.section .text.darwin_error,"ax",@progbits
.globl ___error
.type ___error,@function
___error:
    movabsq $exec_anomalous_darwin_errno_slot, %rax
    ret
.size ___error, .-___error
.section .note.GNU-stack,"",@progbits
