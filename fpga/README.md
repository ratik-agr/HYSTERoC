# FPGA Integration Overview

The synthesizable design consists of `rtl/top/noc_top.v` and its underlying router and control modules. All synthesizable modules use standard Verilog-2001.

Modules in `rtl/bench/` (`traffic_generator`, `packet_sink`, and `performance_monitor`) are simulation models. Board-specific FPGA wrappers, constraints, build scripts, and ready-to-flash board bitstreams live in [../fpga_implementation/README.md](../fpga_implementation/README.md).

Refer to [../docs/fpga.md](../docs/fpga.md) for general integration guidelines, resource estimation, clock constraints, and bring-up steps.
