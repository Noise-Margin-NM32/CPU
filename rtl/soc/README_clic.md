# clic_ahb - NM32 interrupt controller

AHB-Lite slave (slave 6) at `0x7000_0000`. 16 sources, 8 priority levels (3 bits), zero wait states, always OKAY.

## Registers (offsets from 0x7000_0000)

Word accesses only (use LW/SW). `hsize` and byte lanes are ignored.

| Offset | Name | Notes |
|---|---|---|
| 0x00-0x3C | PRIO[n] (n = 0..15) | 3-bit priority. Resets to 0. |
| 0x80 | IP | Pending bits. Write 0 to a bit to clear it. Writing 1 leaves it unchanged. |
| 0x84 | IE | Enable mask. Resets to 0. |
| 0x88 | THRESHOLD | Resets to 0. |

- A source reaches the CPU only if IP and IE are set and `PRIO > THRESHOLD` (strictly). Because PRIO and THRESHOLD both reset to 0, firmware must set PRIO > THRESHOLD for every source it wants to use.
- Among eligible sources the highest PRIO wins. Ties go to the higher source index.
- IP is sticky: any high input sets the bit. If a hardware set and a software clear land in the same cycle, the set wins. A level-type source that is still asserted will therefore re-pend at once. Clear the peripheral's own flag first, then clear IP.

## Source assignment (per NM32_top.sv)

| Bit | Source |
|---|---|
| 0 | I2S RX |
| 1 | I2S TX |
| 2 | FFT |
| 3 | IFFT |
| 4 | DMA RX |
| 5 | DMA TX |
| 6 | GPIO |
| 7 | WDT |
| 8-15 | tied to 0 |

## Bus interface

`hready_i` is the global HREADY (the bus-wide ready that every slave sees). The address-phase capture and the register-write commit happen only when `hready_i` is high, so pipelined accesses survive wait states inserted by other slaves. `hready_o` is this slave's own HREADYOUT and is constant 1. `hready_i` has no default and must be connected.

In `NM32_top.sv`, add this line to the `clic_inst` instantiation (the `clic_HREADY` wire already exists and is driven from `slv_hready_in`):

```verilog
    .hready_i(clic_HREADY),
```
