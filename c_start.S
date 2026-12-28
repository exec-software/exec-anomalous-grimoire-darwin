// Reserve the single thread's errno slot and adjacent guard. At entry the
// kernel supplies a 16-byte aligned zeroed stack. The C caller must exit.
// Either nonzero return from the public consumer reaches the same UD2.
.text
.globl _exec_anomalous_darwin_start
_exec_anomalous_darwin_start:
    subq $32, %rsp
    movl $0x13579bdf, 20(%rsp)
    callq _darwin_consumer
    ud2
