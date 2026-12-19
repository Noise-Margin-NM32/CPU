#!/bin/bash
# Full-SoC debug co-simulation (Verilator). Generates tb_soc_debug.sv from the user's
# tb.sv (unmodified source of truth) by adding JTAG hookup + the sequence in tb_debug_seq.svh.
# usage: run_soc_debug.sh [workdir]   (default /tmp/nm32_dbg_cosim)
set -e
R=$(cd "$(dirname "$0")/../.." && pwd)
V=${VERILATOR:-/home/r_sarang/tools/verilator5/bin/verilator}
W=${1:-/tmp/nm32_dbg_cosim}
TB=$R/NM32_top_temp/NM32_top_temp.srcs/sim_1/new/tb.sv
mkdir -p $W/a/b/c/d/e; ln -sfn $R/firmware $W/firmware
GEN=$W/tb_soc_debug.sv
sed -e '/^        \.jtag_[a-z_]*[ ]*(.*)[,]*$/d' -e '/JTAG debug port tied to defined idle/d' \
    -e 's|^    nm32_top dut (|    reg jtag_tck=0, jtag_tms=1, jtag_tdi=0, jtag_trst_n=0; wire jtag_tdo, jtag_tdo_oe;\n    nm32_top dut (|' \
    -e 's|\.gpio_oe  (gpio_oe),|.gpio_oe  (gpio_oe), .jtag_tck(jtag_tck), .jtag_tms(jtag_tms), .jtag_tdi(jtag_tdi), .jtag_trst_n(jtag_trst_n), .jtag_tdo(jtag_tdo), .jtag_tdo_oe(jtag_tdo_oe)|' \
    -e 's|^\(.*\)\$display("Time=%0t: \[TESTBENCH\] Simulation successful!", \$time);|&\n\1$display("DEBUG-COSIM: %s (errors=%0d, seq_done=%0d)", (dbg_seq_done \&\& dbg_errors==0) ? "ALL PASSED" : "FAILED", dbg_errors, dbg_seq_done);|' \
    -e 's|^endmodule|`include "tb_debug_seq.svh"\nendmodule|' $TB > $GEN
SRC=$( (grep -o '\$PPRDIR/[^"]*\.s\?v"' $R/NM32_top_temp/NM32_top_temp.xpr | tr -d '"' | sed "s|^.PPRDIR|$R/NM32_top_temp|" | awk '!seen[$0]++' | grep -v 'sim_1'; echo $R/NM32_top_temp/NM32_top_temp.srcs/sources_1/new/NM32_top.sv) )
INC=$(for d in $(find $R -maxdepth 2 -type d -not -path '*/.git*' -not -path '*/debug/*'); do echo -n "-I$d "; done)
(cd $W/a/b/c/d/e && rm -rf obj && $V --binary --timing -sv -Wno-fatal -Wno-lint -Wno-style -Wno-GENUNNAMED -Wno-PINMISSING \
   -DNM32_FAST_BOOT $EXTRA_V -j 8 $INC -I$R/debug/deps/common_cells/include -I$R/debug/tb -I$R/NM32_top_temp/NM32_top_temp.srcs/sim_1/new \
   $SRC $GEN --top-module tb -Mdir obj -o Vtb > build.log 2>&1 || { tail -40 build.log; exit 1; }
 ./obj/Vtb | tee sim.log)
