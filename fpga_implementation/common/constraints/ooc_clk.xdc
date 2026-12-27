# Out-of-Context (OOC) clock constraint for noc_top characterization (100 MHz)
create_clock -period 10.000 -name sysclk [get_ports clk]
