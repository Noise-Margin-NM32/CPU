#!/bin/bash
cd "$(dirname "$0")"
V=${VERILATOR:-/home/r_sarang/tools/verilator5/bin/verilator}
rm -rf obj_tb
$V --binary --timing -sv -Wno-fatal -Wno-lint -Wno-style -Wno-GENUNNAMED -Mdir obj_tb \
   -f filelist.f tb/tb_nm32_debug.sv --top-module tb_nm32_debug -o tb_sim >/dev/null 2>obj_tb.log || { tail -30 obj_tb.log; exit 1; }
./obj_tb/tb_sim
