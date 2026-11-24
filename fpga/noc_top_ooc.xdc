# =============================================================================
# noc_top_ooc.xdc : Out-of-Context (OOC) timing constraints for noc_top
# Target: 100 MHz system clock (10.000 ns period), per docs/fpga.md
# =============================================================================

create_clock -period 10.000 -name sysclk [get_ports clk]

# Asynchronous active-low reset is excluded from synchronous timing analysis
set_false_path -from [get_ports rst_n]
