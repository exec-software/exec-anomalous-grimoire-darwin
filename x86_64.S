// Apple x86-64 external spellings. Raw BSD replies use carry. No host calls.
// Each link reserves the first thread's errno slot at initial RSP minus 16.
// The Mach-O object needs a local absolute value to avoid a dynamic fixup.
// Only the two-library link builds the bindings and errno accessor separately.
.ifdef darwin_macho
.set exec_anomalous_darwin_errno_slot, 0x7ffeffeffff0
.text
.else
.section .text.darwin_write,"ax",@progbits
.endif
#ifndef DARWIN_REPLY
.globl _write
.ifndef darwin_macho
.type _write,@function
.endif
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
.ifdef darwin_macho
    jmp _anomalous_darwin_system__exec_anomalous_darwin_write_result
.else
    jmp anomalous_darwin_system__exec_anomalous_darwin_write_result
.size _write, .-_write
.endif

.ifndef darwin_macho
.section .text.darwin_exit,"ax",@progbits
.endif
.globl __exit
.ifndef darwin_macho
.type __exit,@function
.endif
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
.ifndef darwin_macho
.size __exit, .-__exit
.endif

#endif
#ifndef DARWIN_BINDINGS
.ifndef darwin_macho
.section .text.darwin_error,"ax",@progbits
.endif
.globl ___error
.ifndef darwin_macho
.type ___error,@function
.endif
___error:
    movabsq $exec_anomalous_darwin_errno_slot, %rax
    ret
.ifndef darwin_macho
.size ___error, .-___error
.section .note.GNU-stack,"",@progbits
.endif
#endif
