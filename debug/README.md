# NM32 Debug Subsystem (pulp-platform riscv-dbg, RISC-V Debug Spec 0.13)

Nothing here is a custom debug module. The Debug Module (DM) and JTAG DTM are the
unmodified open-source pulp-platform `riscv-dbg` (Solderpad Hardware License 0.51).
Only `rtl/nm32_debug_top.sv` and `rtl/dm_sba_ahb_master.sv` are new NM32 glue.

## Vendored (unmodified) sources
| Dir | Upstream | Commit / tag |
|---|---|---|
| `riscv-dbg/` (src + debug_rom + LICENSE, LICENSE.SiFive) | github.com/pulp-platform/riscv-dbg | `7ae1ceb4a9dcdaf5295b4785b4d0624e8b30b8b3` (master, 2026-12-17) |
| `deps/common_cells/` (+ include/) | github.com/pulp-platform/common_cells | tag `v1.24.0` = `b5ec8905ed7828655155b0ae971023adf793c600` (version pinned by riscv-dbg Bender.yml) |
| `deps/tech_cells_generic/src/tc_clk.sv` | github.com/pulp-platform/tech_cells_generic | tag `v0.2.3` = `63da15065d2270788634562bb2240514a70f76cc` |

Not vendored (unused): `dm_obi_top`, `dmi_test`, `dmi_intf`, `tb/`, docs.
Clock-crossing: JTAG TCK -> HCLK uses upstream `dmi_cdc` (cdc_2phase_clearable); it is part of `dmi_jtag`. Everything else is single-clock (HCLK).
`tc_clk.sv` provides `tc_clk_inverter`/`tc_clk_mux2` (behavioural; used by the TAP) - must be replaced by 28 nm library cells, see ASIC implementation notes.

## Compile order (also `filelist.f`, paths relative to `debug/`; generic order for VCS / DC)
```
+incdir+deps/common_cells/include
deps/tech_cells_generic/src/tc_clk.sv
deps/common_cells/src/{cf_math_pkg,sync,lzc,fifo_v3,cdc_4phase,cdc_reset_ctrlr_pkg,cdc_reset_ctrlr,cdc_2phase_clearable}.sv
riscv-dbg/src/dm_pkg.sv
riscv-dbg/debug_rom/{debug_rom,debug_rom_one_scratch}.sv
riscv-dbg/src/{dm_csrs,dm_mem,dmi_cdc,dmi_jtag_tap,dm_sba,dm_top,dmi_jtag}.sv
rtl/dm_sba_ahb_master.sv
rtl/nm32_debug_top.sv
```
Read as SystemVerilog with `deps/common_cells/include` as include dir and `dm_pkg.sv` first among the riscv-dbg files. Unit top = `nm32_debug_top`; SoC top = `nm32_top`.

## Parameters
`nm32_debug_top`: `DmBaseAddress = 32'h1000_0000` (free 0x1xxx_xxxx slot in current map; DM window is 4 KB), `IdcodeValue = 32'h0000_0001` - **TBD, PLACEHOLDER**: the real IDCODE (version / part number / JEDEC manufacturer) is assigned later. Change only the SoC-top parameter `JTAG_IDCODE` (`NM32_top.sv`), which is passed to `IdcodeValue`; bit 0 must stay 1 (IEEE 1149.1). Testbenches compare against the parameter, not a literal.
`dm_top` as instantiated: `NrHarts=1, BusWidth=32, SelectableHarts=1'b1, ReadByteEnable=1, MaxRegisterAccessWidth=32` (RV32). Fixed by dm_pkg: ProgBufSize=8, DataCount=2.
`DmBaseAddress != 0` selects `debug_rom_one_scratch` (uses a second scratch CSR `dscratch1`).

## nm32_debug_top ports
- Clock/reset: `hclk`, `hresetn` (async, active low, PoR-type, not the ndmreset-affected reset).
- JTAG: in `tck_i, tms_i, trst_ni, td_i`; out `td_o, tdo_oe_o` (pad tristate is SoC's job).
- Core: out `debug_req_o` (level; core must enter Debug Mode, async w.r.t. nothing - already HCLK-synchronous), `ndmreset_o`, `dmactive_o`; in `hart_reset_i`, `unavailable_i` (tie 0).
- AHB-Lite slave (DM window): `s_hsel, s_haddr[31:0], s_htrans[1:0], s_hwrite, s_hsize[2:0], s_hwdata[31:0], s_hready_in` / out `s_hready_out, s_hresp[1:0] (always OKAY), s_hrdata[31:0]`. Costs 1 wait state per access.
- AHB master (SBA), NM32 arbiter style: out `m_hbusreq, m_htrans, m_haddr, m_hwrite, m_hsize, m_hwdata` / in `m_hgrant, m_hready, m_hrdata, m_hresp[1:0]`. NONSEQ held until `hgrant && hready`, then data phase until `hready`; any non-zero `hresp` is reported as SBA error (sberror).

## Core-side requirements (what the CPU must provide)
1. **Debug request**: `debug_req_o` -> core. On assertion the core (when not already in debug mode) saves `dpc`, sets `dcsr.cause`, enters Debug Mode and jumps to `DmBaseAddress + 0x800` (HaltAddress). Exceptions in debug mode jump to `DmBaseAddress + 0x810` (ExceptionAddress); `dret` resumes via `+0x808` handled by DM ROM (the ROM does the `dret`).
2. **Debug ROM / program-buffer memory**: the 4 KB window `[DmBaseAddress, +0xFFF]` must be reachable from the core's *instruction* port (fetch of ROM at 0x800/0x808/0x810, abstract-command code at ~0x338, progbuf at ~0x360) and its *data* port (loads/stores of `data0/1` at +0x380, hart flags at +0x400..). Add the window as a slave on both the IBUS and DBUS decoders (e.g. 0x1000_0000-0x1000_0FFF) and connect to the `s_*` port (needs an AHB-Lite slave mux, or an IBUS/DBUS arbiter in front of it, since there is one slave port).
3. **Halt/resume handshake** (no dedicated wires): the debug ROM writes to `+0x100` (HALTED), `+0x108` (GOING), `+0x110` (RESUMING), `+0x118` (EXCEPTION) with ordinary stores; the DM derives `halted/resumeack` from them. So the core only needs a working Debug Mode.
4. **Debug Mode in the core** (not provided here, the CPU team's job): CSRs `dcsr` (0x7b0), `dpc` (0x7b1), `dscratch0` (0x7b2), `dscratch1` (0x7b3); `dret`; `ebreak` entering debug mode when `dcsr.ebreakm` set; single-step (`dcsr.step`); in Debug Mode: no interrupts, machine mode privilege, exceptions go to ExceptionAddress; `ebreak` in debug mode jumps to HaltAddress/ROM. Triggers (`tselect/tdata`) optional.
5. SBA port: `req/we/addr/be/wdata -> gnt -> rvalid/rdata/err` of `dm_top` is converted by `dm_sba_ahb_master` to the SoC master port; just add it as a new master on the arbiter (`mst_hbusreq/hgrant`).

## Verification (see `lint.sh`, `run_tb.sh`)
- `./lint.sh`: Verilator 5.034 `--lint-only -Wall` on `nm32_debug_top` - 0 errors, 0 warnings (style warnings from upstream code waived in lint.sh).
- `./run_tb.sh`: Verilator `--binary --timing` testbench `tb/tb_nm32_debug.sv`: reads IDCODE and DTMCS over JTAG, writes `dmcontrol.dmactive=1` via DMI and reads it back, reads `dmstatus.version`, does an SBA write that lands in an AHB memory model, and reads the debug ROM (HaltAddress) through the AHB slave window. Expected last line `TEST PASSED`.
- NOT verified: real core halt/resume with OpenOCD, timing/CDC constraints (`constraints/nm32_jtag.sdc` is an unvalidated draft), ASIC synthesis/DFT/CDC sign-off (no EDA tools available), SBA reads/errors, multi-master arbitration with the real `ahb_arbiter`.

## SoC integration (NM32_top.sv)
- DM window 0x1000_0000-0x1000_0FFF is I-bus slave 2 and D-bus slave 7, both through `rtl/dm_ahb_dualport.sv` (per-port capture + shared engine, D priority, I read-only).
- SBA = D-bus master 3. `debug_req_o` -> `u_cpu.debug_req_i`. `ndmreset_o` -> `rstn_sys` (everything but DM/JTAG).
- Top-level pins: `jtag_tck, jtag_tms, jtag_tdi, jtag_trst_n` in; `jtag_tdo, jtag_tdo_oe` out. Existing `tb.sv` leaves them unconnected (fine in Verilator; XSim would see Z - tie them in a testbench).
- `tb/run_soc_debug.sh`: generates a copy of the user's `tb.sv` with JTAG hookup + `tb/tb_debug_seq.svh` and runs it in Verilator. Last line pairs with the firmware's `Simulation successful!`: `DEBUG-COSIM: ALL PASSED`.
- Core fix needed by the upstream ROM: `ebreak` in Debug Mode jumps to HaltAddress (not ExceptionAddress).

## ASIC implementation notes
Target: 28 nm ASIC (Synopsys DC / Innovus / PrimeTime / SpyGlass / VCS). No FPGA flow is used. Draft SDC: `constraints/nm32_jtag.sdc` (placeholder values).

1. **Clock cells (must be replaced).** `deps/tech_cells_generic/src/tc_clk.sv` is behavioural. The TAP (`dmi_jtag_tap`) instantiates `tc_clk_inverter i_tck_inv` (TCK inversion for negedge capture of TDO) and `tc_clk_mux2 i_dft_tck_mux` (selects inverted TCK, or plain TCK in `testmode_i` to bypass the inverter). Replace both modules (not the TAP) with 28 nm library cells: a clock inverter and a clock mux (glitch-safe / CTS-friendly), and mark them `dont_touch` so synthesis keeps them. These are the only `tc_clk_*` instances in the debug subsystem (inside `u_debug.i_dmi_jtag`, instance of `dmi_jtag_tap`).
2. **Async resets and CDC (for SpyGlass CDC/RDC; waivers to be reviewed).**
   - `trst_ni` is an asynchronous reset into the TCK domain (async assert; deassertion not synchronised). Document as RDC waiver or add a TCK-domain reset synchroniser.
   - `dmi_cdc` (`cdc_2phase_clearable`, request/response) crosses TCK <-> HCLK; it is the only intended functional crossing. Its internal reset/clear handshake (`cdc_reset_ctrlr`) also crosses domains. Apply the library CDC handling or `set_max_delay -datapath_only`.
   - `hresetn` is async-assert into HCLK flops (PoR-type).
   - `rstn_sys = rstn & ~ndmreset_q` in `NM32_top.sv` is a combinational AND of the pad reset and a registered flop output, used as an async reset of the SoC. A glitch-free clean reset tree is needed: decide between a reset synchroniser with a registered `rstn_sys` or a library reset gate, then flag the remaining path for RDC review. The DM/JTAG stays on `rstn` only.
3. **DFT.** TCK is used as a clock by the TAP and can also be a test clock: define it in the scan-mode clock plan and mux it with the scan clock where required (`testmode_i` of `dmi_jtag_tap` already bypasses the TCK inverter via `tc_clk_mux2`; the SoC currently ties `testmode_i` low, so integrate it with the DFT scan-mode signal). `jtag_trst_n` must not be tied low in any mode (it holds the TAP in reset); drive it high or from the pad. TAP flops need to be scan-compatible or the TAP excluded with a documented reason.
4. **JTAG pads (to be filled in the IO spec).** `jtag_tdo` with `jtag_tdo_oe` needs a tristate/bidirectional output pad (enable = `jtag_tdo_oe`). Inputs: `jtag_tms`, `jtag_tdi`, `jtag_trst_n` - Schmitt-trigger input with pull-up (IEEE 1149.1); `jtag_tck` - Schmitt-trigger input, pull-down recommended. Pad cell names, drive/ESD, voltage are TBD in the IO spec.
5. **Memories.** The debug module contains no memories (the debug ROM is combinational logic, the program buffer and data registers are flops); nothing to map to SRAM macros.
