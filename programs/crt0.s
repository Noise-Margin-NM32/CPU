.section .text.start
.global _start

_start:
    # Initialize stack pointer to the top of data RAM (16384 bytes = 0x4000)
    li sp, 16384
    
    # Call the main function of the C program
    call main

_halt:
    # Infinite loop if main returns
    j _halt
