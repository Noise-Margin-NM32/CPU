# NM32 JTAG / debug constraints - DRAFT, all values are PLACEHOLDERS (not validated with any tool).
# Synopsys SDC syntax. Port names are those of the SoC top `nm32_top` (NM32_top.sv).

# ---- Placeholder parameters (override before sourcing) --------------------------------
# JTAG TCK max = core clk/4 or less; default 20 MHz / 50 ns, to be agreed.
if {![info exists JTAG_TCK_PERIOD]}   { set JTAG_TCK_PERIOD 50.0 }   ;# ns, placeholder
if {![info exists CORE_CLK_PERIOD]}   { set CORE_CLK_PERIOD 10.0 }   ;# ns, placeholder: use the SoC clock constraint
if {![info exists JTAG_IO_DELAY_PCT]} { set JTAG_IO_DELAY_PCT 0.30 } ;# fraction of TCK period, placeholder
if {![info exists JTAG_TCK_UNCERT]}   { set JTAG_TCK_UNCERT 1.0 }    ;# ns, placeholder
if {![info exists JTAG_TCK_TRAN]}     { set JTAG_TCK_TRAN 0.5 }      ;# ns, placeholder

set jtag_io_delay [expr {$JTAG_TCK_PERIOD * $JTAG_IO_DELAY_PCT}]

# ---- Clocks ---------------------------------------------------------------------------
create_clock -name jtag_tck -period $JTAG_TCK_PERIOD [get_ports jtag_tck]
# The SoC clock port is `clk`. Normally defined in the main SoC SDC; keep only one definition.
if {[sizeof_collection [get_clocks -quiet clk]] == 0} {
    create_clock -name clk -period $CORE_CLK_PERIOD [get_ports clk]
}
set_clock_uncertainty $JTAG_TCK_UNCERT [get_clocks jtag_tck]
set_clock_transition  $JTAG_TCK_TRAN   [get_clocks jtag_tck]

# TCK is asynchronous to the core clock.
set_clock_groups -asynchronous -group [get_clocks jtag_tck] -group [get_clocks clk]

# ---- Resets ---------------------------------------------------------------------------
# TRSTn is an asynchronous reset input; do not time it.
set_false_path -from [get_ports jtag_trst_n]

# ---- I/O timing relative to TCK (placeholders) ----------------------------------------
set_input_delay  -clock jtag_tck $jtag_io_delay [get_ports {jtag_tms jtag_tdi}]
# TDO changes on the falling edge of TCK in the TAP; adjust the clock edge after the pad spec.
set_output_delay -clock jtag_tck $jtag_io_delay [get_ports {jtag_tdo jtag_tdo_oe}]

# ---- CDC (NOTE) -----------------------------------------------------------------------
# NOTE: the dmi_cdc crossings (TCK <-> clk, cdc_2phase_clearable inside dmi_jtag) are cut by the
# asynchronous clock groups above, so their data paths need explicit bounds. Either rely on the
# library CDC handling, or constrain the crossing paths explicitly, e.g.
#   set_max_delay <value> -datapath_only -from [get_cells <dmi_cdc source flops>] -to [get_cells <dmi_cdc dest sync flops>]
# Instance paths and values are to be filled in after synthesis (hierarchy not final).
