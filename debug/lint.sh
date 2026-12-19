#!/bin/bash
# Lint the debug subsystem. Run from anywhere.
cd "$(dirname "$0")"
V=${VERILATOR:-/home/r_sarang/tools/verilator5/bin/verilator}
# Upstream riscv-dbg is vendored unmodified; waive style warnings coming from it.
$V --lint-only -sv -Wall -Wno-fatal -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM -Wno-DECLFILENAME \
   -Wno-PINCONNECTEMPTY -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-IMPORTSTAR -Wno-UNDRIVEN -Wno-GENUNNAMED \
   -f filelist.f --top-module nm32_debug_top "$@"
