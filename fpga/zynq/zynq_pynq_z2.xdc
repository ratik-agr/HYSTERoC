# =============================================================================
# zynq_pynq_z2.xdc : Constraints for PYNQ-Z2 / Arty Z7-20 (xc7z020clg400-1)
# =============================================================================

# PS7 FCLK0 @ 40 MHz (25.000 ns) for clean positive setup slack on noc_top
create_clock -period 25.000 -name fclk0 [get_pins u_ps7/FCLKCLK[0]]

# Asynchronous reset from PS7 FCLKRESETN[0]
set_false_path -from [get_pins u_ps7/FCLKRESETN[0]]

# PYNQ-Z2 / Arty Z7-20 User LEDs
set_property -dict { PACKAGE_PIN R14 IOSTANDARD LVCMOS33 } [get_ports { led[0] }];
set_property -dict { PACKAGE_PIN P14 IOSTANDARD LVCMOS33 } [get_ports { led[1] }];
set_property -dict { PACKAGE_PIN N16 IOSTANDARD LVCMOS33 } [get_ports { led[2] }];
set_property -dict { PACKAGE_PIN M14 IOSTANDARD LVCMOS33 } [get_ports { led[3] }];
