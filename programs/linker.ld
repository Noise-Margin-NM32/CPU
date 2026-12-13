MEMORY
{
    ROM (rx)  : ORIGIN = 0x00000000, LENGTH = 16K   /* 4096 instruction words (16384 bytes) */
    RAM (w)   : ORIGIN = 0x00000000, LENGTH = 16K   /* 4096 data words (16384 bytes) */
}

SECTIONS
{
    /* Code section maps directly to Instruction ROM */
    .text : {
        *(.text.start)
        *(.text)
        *(.text.*)
    } > ROM

    /* Uninitialized variables (like our mem array) map to start of RAM */
    .bss : {
        *(.bss)
        *(.bss.*)
        *(COMMON)
    } > RAM

    /* Data and Read-Only Constants map to Data RAM */
    .data : {
        *(.data)
        *(.data.*)
        *(.rodata)
        *(.rodata.*)
    } > RAM AT > ROM
}
