# SoC reference (from NM32_temp, branch self-cpu)

`NM32_top.sv` is the full NM32 SoC top used with this CPU and the debug module.
It is a reference copy only: it instantiates peripherals (FFT, IFFT, DMA, I2S, GPIO,
SPI flash, WDT, SRAM, AHB/APB bridge) that live in the NM32_temp repo, so it does not
compile standalone here. Source of truth: https://github.com/Noise-Margin-NM32/NM32_temp (branch self-cpu).

The full-SoC debug co-simulation (`debug/tb/run_soc_debug.sh`) also needs that repo.
The core-level regression (`cpu_tb/run.sh`) and the debug module smoke test
(`debug/run_tb.sh`, `debug/lint.sh`) are self-contained.
