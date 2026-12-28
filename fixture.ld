/* ELF is a private static-link intermediate. Anomalous wraps the single
   resolved RX range with the Mach-O header and LC_UNIXTHREAD. */
OUTPUT_FORMAT(elf64-x86-64)
ENTRY(exec_anomalous_darwin_start)
exec_anomalous_darwin_errno_slot = 0x7ffefff00000 - 16;
PHDRS { image PT_LOAD FLAGS(5); }
SECTIONS {
    .text 0x100000168 : {
        *(.text.darwin_caller)
        . = 0xc8;
        *(.rodata.darwin_message)
        . = 0xd8;
        *(.text.darwin_write)
        . = 0x108;
        *(.text.darwin_exit)
        . = 0x128;
        *(.text.darwin_error)
        . = 0x138;
        *(.text .text.* .ltext .ltext.*)
        . = 0x197;
        BYTE(0xcc)
    } :image =0xcccccccc
    .unexpected : { *(.data .bss .got .got.* .igot.* .iplt .rela.* COMMON) }
    ASSERT(SIZEOF(.unexpected) == 0, "unexpected runtime storage or relocations")
    /DISCARD/ : { *(.comment .note.GNU-stack .eh_frame .eh_frame.*) }
}
