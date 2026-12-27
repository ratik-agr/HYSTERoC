# FPGA Implementation (`fpga_implementation/`)

Board-specific FPGA implementations for HYSTERoC (`p1p_nodrain_v6`, **80 MHz**, `0` failing timing endpoints on all 3 targets).

## Folder Structure

* [`arty/`](arty/README.md) — **Digilent Arty A7-100T** (`xc7a100tcsg324-1`, also supports A7-35T): top RTL, `.xdc`, Vivado build Tcl, UART decoder, and [`arty/board_files/`](arty/board_files) (`.bit` + reports).
* [`nexys/`](nexys/README.md) — **Digilent Nexys A7-100T** (`xc7a100tcsg324-1`, also supports A7-50T): top RTL, `.xdc`, Vivado build Tcl, UART decoder, and [`nexys/board_files/`](nexys/board_files) (`.bit` + reports).
* [`z2/`](z2/README.md) — **TUL PYNQ-Z2** (`xc7z020clg400-1`): AXI4-Lite wrapper, `.xdc`, Block Design build Tcl, Python overlay script, and [`z2/board_files/`](z2/board_files) (`.bit`, `.hwh`, `run_pynq_overlay.py`, reports).
* `common/` — Shared FPGA performance monitor (`fpga_perf_monitor.v`), BIST+UART controller (`hysteroc_bist_uart.v`, `uart_tx.v`), simulation testbenches (`tb/`), OOC synthesis script & isolated wrapper (`scripts/synth_ooc.tcl`, `scripts/noc_top_ooc_wrap.v`), and OOC reports (`ooc_reports/`, including isolated Artix-7 [`ISOLATED_OOC_REPORT.md`](common/ooc_reports/xc7a100tcsg324-1_isolated/ISOLATED_OOC_REPORT.md)).

## Summary Comparison (`p1p_nodrain_v6` @ 80 MHz)

| Board | Slice LUTs | FFs | BRAM / DSP | WNS | $F_{\max}$ | Ready-to-Deploy Folder |
|---|---:|---:|---:|---:|---:|---|
| **PYNQ-Z2** | 14,514 (27.28%) | 8,541 (8.03%) | 0 / 0 | +0.036 ns | 80.23 MHz | [`z2/board_files/`](z2/board_files) |
| **Arty A7-100T** | 11,397 (17.98%) | 6,405 (5.05%) | 0 / 0 | +0.235 ns | 81.53 MHz | [`arty/board_files/`](arty/board_files) |
| **Nexys A7-100T** | 11,438 (18.04%) | 6,405 (5.05%) | 0 / 0 | +0.041 ns | 80.26 MHz | [`nexys/board_files/`](nexys/board_files) |

## Simulating the FPGA Wrappers (Icarus Verilog)

```bash
# AXI4-Lite wrapper (PYNQ-Z2)
iverilog -g2005-sv -Irtl/common -o /tmp/hysteroc_axi_tb.vvp -f sim/hysteroc.f \
  rtl/bench/traffic_generator.v rtl/bench/packet_sink.v \
  fpga_implementation/common/rtl/fpga_perf_monitor.v \
  fpga_implementation/z2/hysteroc_axi_lite.v \
  fpga_implementation/common/tb/hysteroc_axi_lite_tb.v && vvp /tmp/hysteroc_axi_tb.vvp

# BIST + UART wrapper (Arty A7 / Nexys A7)
iverilog -g2005-sv -Irtl/common -o /tmp/hysteroc_bist_tb.vvp -f sim/hysteroc.f \
  rtl/bench/traffic_generator.v rtl/bench/packet_sink.v \
  fpga_implementation/common/rtl/fpga_perf_monitor.v \
  fpga_implementation/common/rtl/uart_tx.v \
  fpga_implementation/common/rtl/hysteroc_bist_uart.v \
  fpga_implementation/common/tb/hysteroc_bist_uart_tb.v && vvp /tmp/hysteroc_bist_tb.vvp
```
