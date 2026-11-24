# FPGA Integration Overview

The synthesizable design consists of `rtl/top/noc_top.v` and its underlying router and control modules. All synthesizable modules use standard Verilog-2001.

Modules in `rtl/bench/` (`traffic_generator`, `packet_sink`, and `performance_monitor`) are simulation models. Replace these modules with real hardware source and sink interfaces during FPGA implementation.

Refer to [../docs/fpga.md](../docs/fpga.md) for detailed integration instructions, resource estimation, clock constraints, and bring-up steps.

For Zynq-7000 (`xc7z020clg400-1`), see [../docs/synthesis_zynq.md](../docs/synthesis_zynq.md). Use `make synth` for Out-of-Context characterization (`baseline`, `nodrain`, `xy_only`) and `make zynq-soc` (via [`zynq/build_zynq_bd.tcl`](zynq/build_zynq_bd.tcl)) to build the PS7 + AXI4-Lite SoC wrapper and bitstream.
