#!/bin/bash
# cpu_tb regression: generates programs (python), compiles with iverilog, runs.
set -e
cd "$(dirname "$0")"
IVL=${IVERILOG:-/home/r_sarang/.local/bin/iverilog}
VVP=${VVP:-$(dirname $IVL)/vvp}
OUT=${OUT:-build}
mkdir -p $OUT
python3 gen.py $OUT
$IVL -g2012 -o $OUT/tb.vvp tb_cpu_debug.v ../rtl/top_piplined.v ../rtl/control_unit.v ../rtl/csr_unit.v \
     ../rtl/program_counter.v ../rtl/register_file.v ../rtl/alu.sv ../rtl/alu_int.sv ../rtl/multiplier.sv ../rtl/divider.sv
$VVP $OUT/tb.vvp +DIR=$OUT $EXTRA | tee $OUT/run.log
grep -q "ALL TESTS PASSED" $OUT/run.log
