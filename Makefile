# ============================================================
#  RISC-V Bare-Metal C Compilation Makefile
# ============================================================

# Toolchain prefix (cross-compiler)
CROSS_COMPILE ?= riscv32-unknown-elf-

CC      = $(CROSS_COMPILE)gcc
OBJCOPY = $(CROSS_COMPILE)objcopy
OBJDUMP = $(CROSS_COMPILE)objdump

# Directories
PROG_DIR = programs
FW_DIR   = firmware

# Files
SRC_C   = $(PROG_DIR)/program.c
SRC_STRESS_C = $(PROG_DIR)/stress_program.c
SRC_S   = $(PROG_DIR)/crt0.s
LDS     = $(PROG_DIR)/linker.ld
ELF     = $(PROG_DIR)/program.elf
BIN     = $(PROG_DIR)/program.bin
HEX     = $(FW_DIR)/program.hex
STRESS_ELF = $(PROG_DIR)/stress.elf
STRESS_BIN = $(PROG_DIR)/stress.bin
STRESS_HEX = $(FW_DIR)/stress.hex

SRC_FFT_C    = $(PROG_DIR)/fft_program.c
FFT_ELF      = $(PROG_DIR)/fft.elf
FFT_BIN      = $(PROG_DIR)/fft.bin
FFT_HEX      = $(FW_DIR)/fft.hex

# Compiler flags
CFLAGS  = -march=rv32im -mabi=ilp32 -ffreestanding -O3 -nostdlib -nostartfiles -fno-delete-null-pointer-checks -T $(LDS)

.PHONY: all clean compile hex disassemble stress stress_hex fft fft_hex

all: hex stress_hex fft_hex

$(ELF): $(SRC_S) $(SRC_C) $(LDS)
	@mkdir -p $(FW_DIR)
	$(CC) $(CFLAGS) $(SRC_S) $(SRC_C) -o $(ELF)

$(BIN): $(ELF)
	$(OBJCOPY) -O binary $(ELF) $(BIN)

$(HEX): $(BIN)
	@mkdir -p $(FW_DIR)
	od -An -tx4 -w4 -v $(BIN) | tr -d ' ' > $(HEX)
	@echo "--------------------------------------------------------"
	@echo "Success! Compiled: $(SRC_C) -> $(HEX)"
	@echo "--------------------------------------------------------"

$(STRESS_ELF): $(SRC_S) $(SRC_STRESS_C) $(LDS)
	@mkdir -p $(FW_DIR)
	$(CC) $(CFLAGS) $(SRC_S) $(SRC_STRESS_C) -o $(STRESS_ELF)

$(STRESS_BIN): $(STRESS_ELF)
	$(OBJCOPY) -O binary $(STRESS_ELF) $(STRESS_BIN)

$(STRESS_HEX): $(STRESS_BIN)
	@mkdir -p $(FW_DIR)
	od -An -tx4 -w4 -v $(STRESS_BIN) | tr -d ' ' > $(STRESS_HEX)
	@echo "--------------------------------------------------------"
	@echo "Success! Compiled: $(SRC_STRESS_C) -> $(STRESS_HEX)"
	@echo "--------------------------------------------------------"

$(FFT_ELF): $(SRC_S) $(SRC_FFT_C) $(LDS)
	@mkdir -p $(FW_DIR)
	$(CC) $(CFLAGS) $(SRC_S) $(SRC_FFT_C) -o $(FFT_ELF)

$(FFT_BIN): $(FFT_ELF)
	$(OBJCOPY) -O binary $(FFT_ELF) $(FFT_BIN)

$(FFT_HEX): $(FFT_BIN)
	@mkdir -p $(FW_DIR)
	od -An -tx4 -w4 -v $(FFT_BIN) | tr -d ' ' > $(FFT_HEX)
	@echo "--------------------------------------------------------"
	@echo "Success! Compiled: $(SRC_FFT_C) -> $(FFT_HEX)"
	@echo "--------------------------------------------------------"

fft: $(FFT_HEX) $(FFT_ELF)
	$(OBJDUMP) -d $(FFT_ELF) > $(PROG_DIR)/fft.dis

fft_hex: $(FFT_HEX)

stress: $(STRESS_HEX) $(STRESS_ELF)
	$(OBJDUMP) -d $(STRESS_ELF) > $(PROG_DIR)/stress.dis

stress_hex: $(STRESS_HEX)

disassemble: $(ELF)
	$(OBJDUMP) -d $(ELF) > $(PROG_DIR)/program.dis

compile: $(ELF)

hex: $(HEX)

clean:
	rm -f $(ELF) $(BIN) $(HEX) $(PROG_DIR)/program.dis $(STRESS_ELF) $(STRESS_BIN) $(STRESS_HEX) $(PROG_DIR)/stress.dis $(FFT_ELF) $(FFT_BIN) $(FFT_HEX) $(PROG_DIR)/fft.dis sim/cpu_sim sim/c_sim sim/ahb_stress_sim sim/*.vcd *.vcd

