# NM32 SoC Specification Document 2.0 (Updated)

## Function of the SoC
The proposed System-on-Chip (SoC) is designed to selectively filter specific sounds from real-time audio based on reference audio samples recorded by the user. The primary application is in assistive headphones for people on the autism spectrum, who may find certain individual-specific sounds triggering. Instead of conventional active noise cancellation, which suppresses all environmental sound, this system allows users to suppress only personalised, selected sounds while allowing the rest of the auditory environment to remain audible.

The filtering is achieved by comparing the spectral characteristics of incoming real-time audio with the spectral characteristics of previously recorded trigger sounds.

The SoC operates in two modes: record mode and real-time mode, which can be toggled using a GPIO push button. In record mode, the user records fixed-length audio samples of sounds they wish to suppress using a microphone. These samples are processed to learn characteristic spectral patterns of the trigger sound. In real-time mode, the SoC continuously captures environmental audio through the microphone, processes it, and outputs filtered audio to a DAC connected to headphones.

In both modes, audio input is received through a microphone that transmits PCM samples via an I²S interface. The incoming samples are collected into frames and passed to an FFT accelerator for spectral analysis. The FFT output is then processed by the CPU. After the required processing in the spectral domain, the modified frequency components are forwarded to the IFFT block for time-domain reconstruction of the audio signal. The reconstructed samples are then transmitted through the I²S interface to the DAC.

In record mode, the recorded audio is used to compute feature vectors representing the characteristic spectral directions of the trigger sound. These vectors are learned using Oja’s rule. In real-time mode, each incoming frame’s spectrum is compared against the learned trigger subspace to attenuate the frequency bins corresponding to the trigger sound’s learned patterns.

## High-level Architecture & Dataflow
The SoC has been upgraded to a **Zero-Copy Ping-Pong architecture**. 

### Block Diagram
```mermaid
graph TD
    subgraph "External Audio"
        MIC[Microphone]
        SPK[Speaker]
    end

    subgraph "NM32 SoC"
        CPU[RV32I CPU]
        AHB{AHB System Bus}
        
        ROM[Boot ROM\nSlave 0]
        I2S_RX[I2S RX FIFO\nSlave 1]
        I2S_TX[I2S TX FIFO\nSlave 6]
        
        PP_RAM[(Ping-Pong SRAM\nSlave 4)]
        
        FFT[FFT Accelerator\nSlave 3]
        IFFT[IFFT Accelerator\nSlave 5]

        CPU <--> AHB
        AHB <--> ROM
        AHB <--> I2S_RX
        AHB <--> I2S_TX
        AHB <--> PP_RAM
        AHB <--> FFT
        AHB <--> IFFT

        %% Zero-copy direct connections
        FFT <-.->|Direct Hardware Link\nZero-Copy| PP_RAM
        IFFT <-.->|Direct Hardware Link\nZero-Copy| PP_RAM
    end

    MIC --> I2S_RX
    I2S_TX --> SPK
```

### Zero-Copy Hardware Flow
Previously, data was moved around extensively via DMA and the AHB bus. The new architecture features a dedicated, direct hardware connection between the FFT/IFFT accelerators and a shared **Ping-Pong SRAM buffer**. 
- The SRAM is divided into two distinct banks (Bank 0 and Bank 1) governed by a hardware `PING_PONG_CTRL` switch.
- While the hardware accelerators (FFT/IFFT) compute data in-place on one bank without using the AHB bus, the CPU (or DMA in the future) can simultaneously stream I²S audio in and out of the other bank.
- This entirely bypasses the AHB bus during mathematical processing, avoiding bottlenecks and saving thousands of clock cycles per frame.

## Interface pins
Port name | Direction | Function | Voltage (V)
--- | --- | --- | ---
core_clk | Input | Primary clock source | 1.8
rst_n | Input | SoC reset | 1.8
rx_i2s_sck | Output | Serial clock to MIC ADC | 1.8
rx_i2s_sd | Input | Serial data from MIC ADC | 1.8
rx_i2s_ws | Output | Serial Word select to MIC ADC | 1.8
tx_i2s_sck | Output | Serial clock to Speaker DAC | 1.8
tx_i2s_sd | Output | Serial data to Speaker DAC | 1.8
tx_i2s_ws | Output | Serial Word to Speaker DAC | 1.8
rec_real | Input | 1’b1 - record mode, 1’b0 - real time mode | 1.8
clr_rec | Input | Clears the recorded trigger patterns | 1.8
spi_sck | Output | SPI clock | 1.8
spi_mosi | Output | SPI Master out Slave in | 1.8
spi_miso | Input | SPI Master in Slave out | 1.8
spi_cs | Output | SPI chip select | 1.8
jtag_tck / jtag_tms / jtag_tdi / jtag_trst_n | Input | JTAG TAP inputs (RTL names in `nm32_top`; TRST_n is an async active-low TAP reset) | 1.8
jtag_tdo / jtag_tdo_oe | Output | JTAG TDO and its output-enable (pad tristate: drive TDO only when `jtag_tdo_oe`=1) | 1.8
func_test | Input | JTAG compliance pin (0 - func, 1 - test) | 1.8

## Clocks
Clock name | Clock frequency | Source
--- | --- | ---
core_clk | 150MHz - 200MHz | External source - through clock IO
i2s_lrclk | 15KHz | Divided from core_clk
i2s_blclk | 1MHz | Divided from core_clk
i2s_mclk | 3.84MHz | TBD (external source!)
spi_clk | 25MHz | Divided from core_clk
apb_clk | 75MHz - 100MHz | 1:2 of core_clk
ahb_clk | 150MHz - 200MHz | 1:1 of core_clk

## Key modules

### CPU & Instructions Used
**ISA:** RV32I processor with the M extension 
**Pipeline:** 1–3 stage in-order
**Privilege:** M-mode
**Memory:** Ping-Pong SRAM (on chip), Boot ROM

### FFT / IFFT Accelerators
A 256-point FFT accelerator is used for frequency domain calculations. It performs FFT as well as IFFT.
- **Direct Memory Access:** Accelerators directly access the shared Ping-Pong RAM for zero-copy computation.
- **Software Twiddle Factors (ROM Removal):** The massive twiddle ROM has been removed. Twiddle factors (sine/cosine coefficients) are embedded as software constants in the firmware (`.rodata`). During boot, the CPU loads these factors into a small internal twiddle RAM inside the accelerators over the AHB bus. This provides software flexibility and saves silicon area.

### Memory Modules
- **Ping-Pong SRAM Bank 0 & Bank 1:** Replaces individual scratchpads and FIFOs. Acts simultaneously as the FFT scratchpad, IFFT scratchpad, and Data RAM. Data is computed in-place. Read requests feature 1 wait-state to ensure absolute data integrity and prevent garbage data propagation.
- **Boot ROM:** Internal ROM for initial code execution.
- **I²S FIFOs:** Small FIFOs for RX and TX (currently 16 words, subject to increase) acting as the bridge for audio streaming.

## Memory map (AHB)
Region | Base - End | Slave | Reachable from
--- | --- | --- | ---
Boot ROM | 0x0000_0000 - 0x0000_FFFF | boot_rom_ahb | I-bus, D-bus
Debug Module window | 0x1000_0000 - 0x1000_0FFF | riscv-dbg `dm_mem` (debug ROM, progbuf, data0/1, hart flags) | I-bus, D-bus (via `dm_ahb_dualport`)
APB peripherals | 0x2000_0000 - 0x200F_FFFF | AHB-APB bridge | D-bus
SRAM | 0x3000_0000 - 0x3000_FFFF | SRAM_1024x32_ahb_wrapper | I-bus, D-bus
FFT / scratchpad / IFFT | 0x4000_0000 / 0x5000_0000 / 0x6000_0000 | accelerators | D-bus
CLIC | 0x7000_0000 - 0x7000_0FFF | clic_ahb | D-bus

D-bus masters: 0 CPU data, 1 DMA RX, 2 DMA TX, 3 Debug System Bus Access (SBA).

## Debug (JTAG)
- **IP:** unmodified pulp-platform `riscv-dbg` (RISC-V Debug Spec 0.13: JTAG DTM + Debug Module, abstract commands, program buffer, SBA); NM32-specific glue only in `debug/rtl/`. IDCODE is **TBD (assigned later)**; the SoC-top parameter `JTAG_IDCODE` currently holds the placeholder `0x0000_0001` (version/part/manufacturer = 0, bit 0 = 1 per IEEE 1149.1). ASIC notes (clock cells, CDC/reset, DFT, pads) are in `debug/README.md`; draft constraints in `debug/constraints/nm32_jtag.sdc`.
- **Core:** `top_piplined` implements Debug Mode (dcsr/dpc/dscratch0/1, dret, ebreak, single-step). `debug_req_o` of the DM drives `debug_req_i`; the core halts into `0x1000_0800`, exceptions in Debug Mode go to `0x1000_0810`, an `ebreak` in Debug Mode returns to `0x1000_0800`.
- **Bus access:** the core fetches debug ROM code over the I-bus and reads/writes the DM flag/data registers over the D-bus; the single DM slave port sits behind `dm_ahb_dualport` (each access costs several wait states). SBA is a D-bus master (slot 3).
- **Reset:** `ndmreset` resets the whole SoC except the Debug Module/JTAG (`rstn_sys = rstn & ~ndmreset`); the DM runs on the power-on `rstn` only.
- **Simulation:** `debug/tb/run_soc_debug.sh` runs the full SoC with firmware and a JTAG halt / register / SBA / single-step / resume sequence (see `debug/README.md`).

## Work in progress / Roadmap
Based on the current architecture shift (50-60% completion), the remaining tasks focus heavily on microcontroller-level orchestration and software algorithms:
1. **Interrupts (PLIC):** Hook up the `fft_done`, `ifft_done`, and I2S FIFO flags to the PLIC (Interrupt Controller) and write C ISRs to replace CPU polling.
2. **DMA Controller Integration:** Connect the DMA to the AHB bus, configuring channels to handle I²S streaming to/from the Ping-Pong RAM in the background.
3. **SPI & External Flash:** Integrate the SPI controller to boot from external Flash and load instructions into an ITCM/DTCM separated structure.
4. **Peripherals Initialization:** Integrate and write drivers for GPIO, Watchdog, etc.
5. **Reset Controller:** Implement a dedicated Reset Controller (currently relying on simple active-low reset).
6. **Audio Filtration Algorithm:** Implement the high-level C audio filtration algorithm logic that sits between the FFT and IFFT processing phases.
