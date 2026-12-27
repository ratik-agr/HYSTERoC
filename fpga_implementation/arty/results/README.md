# Arty A7-100T Hardware Verification Results

Measured on a **Digilent Arty A7-100T** (`xc7a100tcsg324-1`) running the prebuilt `p1p_nodrain_v6` bitstream ([`hysteroc_arty_a7.bit`](../board_files/hysteroc_arty_a7.bit)) at **80 MHz**, programmed via **Vivado 2026.1 Hardware Manager** (`End of startup status: HIGH`).

Telemetry was captured over USB-UART (`/dev/ttyUSB1`, `115200 8N1`) using [`read_uart.py`](../read_uart.py) with `40,000` measurement cycles per run.

## Files in This Folder

* [`arty_a7_sweep_results.csv`](arty_a7_sweep_results.csv) — Structured 16-point sweep table (4 patterns × 4 loads).
* [`arty_a7_uart_raw.log`](arty_a7_uart_raw.log) — Clean decoded UART capture log (18 lines, including repeated runs).
* [`arty_a7_board.jpg`](arty_a7_board.jpg) — Board photo showing `LD8` (`DONE`), `LD5` (`meas_done`), and `LD7` (`any_err` OFF).

## Board Verification

![Digilent Arty A7-100T running HYSTERoC](arty_a7_board.jpg)

| LED | Signal | Observed State |
|---|---|---|
| `LD11` | `POWER` | Red ON |
| `LD8` | `DONE` | Green ON (FPGA configured) |
| `LD5` | `meas_done` | Green ON (measurement complete) |
| `LD4` | `active_mode` | OFF (XY mode at end of idle run) |
| `LD6` | `meas_en` | OFF (post-measurement idle) |
| `LD7` | `any_err` | **OFF** (`0` errors across all runs) |

## Post-Implementation Timing Summary (`impl_timing.rpt`)

From [`../board_files/impl_timing.rpt`](../board_files/impl_timing.rpt):

| Check | Worst Slack | Total Slack | Failing / Total Endpoints |
|---|---:|---:|---:|
| Setup (`WNS` / `TNS`) | `+0.235 ns` | `0.000 ns` | **`0` / `25,166`** |
| Hold (`WHS` / `THS`) | `+0.035 ns` | `0.000 ns` | **`0` / `25,166`** |
| Pulse Width (`WPWS` / `TPWS`) | `+3.000 ns` | `0.000 ns` | **`0` / `8,587`** |

## Full 16-Point Hardware Sweep (`p1p_nodrain_v6`, 80 MHz, 40,000 cycles)

| Pattern | Load | Throughput | Packets | Total Latency (cyc) | Net Latency (cyc) | Mode Switches (`sw`) | Ping-Pong (`pp50`) | Blocked (`blk`) | Dropped (`drop`) | Error (`err`) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `uniform` | `0.20` | `0.199` | `31909` | `10.36` | `7.70` | `747` | `514` | `0` | `0` | `0` |
| `uniform` | `0.30` | `0.299` | `47891` | `11.93` | `8.70` | `751` | `493` | `0` | `10` | `0` |
| `uniform` | `0.45` | `0.443` | `70922` | `18.09` | `12.39` | `6` | `3` | `0` | `903` | `0` |
| `uniform` | `0.60` | `0.499` | `79866` | `36.22` | `20.52` | `0` | `0` | `0` | `16731` | `0` |
| `transpose` | `0.20` | `0.150` | `23956` | `11.16` | `8.49` | `853` | `604` | `0` | `0` | `0` |
| `transpose` | `0.30` | `0.224` | `35906` | `12.93` | `9.62` | `848` | `600` | `0` | `8` | `0` |
| `transpose` | `0.45` | `0.333` | `53313` | `18.69` | `12.91` | `26` | `13` | `0` | `593` | `0` |
| `transpose` | `0.60` | `0.406` | `64906` | `30.03` | `17.76` | `0` | `0` | `0` | `7418` | `0` |
| `complement` | `0.20` | `0.199` | `31911` | `12.11` | `9.45` | `958` | `692` | `0` | `0` | `0` |
| `complement` | `0.30` | `0.299` | `47870` | `15.49` | `12.04` | `140` | `75` | `0` | `28` | `0` |
| `complement` | `0.45` | `0.422` | `67568` | `33.95` | `22.74` | `0` | `0` | `0` | `4429` | `0` |
| `complement` | `0.60` | `0.485` | `77610` | `47.13` | `27.37` | `0` | `0` | `0` | `19203` | `0` |
| `hotspot` | `0.20` | `0.198` | `31727` | `17.97` | `13.89` | `490` | `322` | `0` | `253` | `0` |
| `hotspot` | `0.30` | `0.229` | `36604` | `70.45` | `40.89` | `0` | `0` | `0` | `12025` | `0` |
| `hotspot` | `0.45` | `0.237` | `37979` | `92.28` | `46.77` | `0` | `0` | `0` | `35508` | `0` |
| `hotspot` | `0.60` | `0.246` | `39355` | `98.95` | `47.26` | `0` | `0` | `0` | `59289` | `0` |

*All 16 runs completed with `err=0` and `blk=0`. Nonzero `drop` counts at higher loads are expected source-queue backpressure drops when offered load exceeds network acceptance.*

## Comparison vs. Theoretical Bounds & Verilator Simulation

### Zero-Load Latency vs. Hardware (`load=0.20`)

For a 4×4 mesh with 4-flit wormhole packets, zero-load latency is `avg_hops + 4` cycles:

| Pattern | Avg Hops | Theoretical `ZL` | Arty `net_lat` | Contention Overhead |
|---|---:|---:|---:|---:|
| `uniform` | `2.67` | `6.67` cyc | `7.70` cyc | `+1.03` cyc |
| `transpose` | `3.33` | `7.33` cyc | `8.49` cyc | `+1.16` cyc |
| `complement` | `4.00` | `8.00` cyc | `9.45` cyc | `+1.45` cyc |

### Peak Throughput vs. Analytical Bounds (`load=0.60`)

| Pattern | Analytical Limit (flits/node/cyc) | Arty Peak | Notes |
|---|---:|---:|---|
| `uniform` | `0.938` (bisection) | `0.499` | Single-VC wormhole HoL blocking, 4-flit FIFO depth |
| `complement` | `0.500` (bisection) | `0.485` | **97%** of ideal bisection bandwidth |
| `transpose` | `0.250` (uniform-rate XY link; `0.750` active bisection) | `0.406` | Odd–Even spreads load off `(1,0)→(0,0)`; diagonal nodes do not inject (`0.75×` active) |
| `hotspot` | `0.222` (node `0` ejection, `hot_pct=25%`) | `0.246` | Non-uniform dropping lets node `0` and nearby nodes inject slightly above `0.222` |

### Hardware vs. Verilator RTL Simulation ([`docs/experiments.md`](../../../docs/experiments.md#72-v6-fixed-load-comparison-verilator-60000-cycles))

| Pattern | Load | Throughput (Sim / Arty) | Mean `tot_lat` (Sim / Arty) | Switches scaled to 40k (Sim × ⅔ / Arty) |
|---|---:|---:|---:|---:|
| `uniform` | `0.30` | `0.299` / `0.299` | `11.89` / `11.93` | `783` / `751` |
| `uniform` | `0.45` | `0.443` / `0.443` | `18.27` / `18.09` | `2` / `6` |
| `transpose` | `0.30` | `0.224` / `0.224` | `12.86` / `12.93` | `923` / `848` |
| `transpose` | `0.45` | `0.333` / `0.333` | `18.44` / `18.69` | `17` / `26` |
| `complement` | `0.30` | `0.299` / `0.299` | `15.44` / `15.49` | `137` / `140` |

## Key Observations

* **Deterministic repeatability**: Repeated `BTN0` presses with identical `SW[3:0]` produced bit-identical counts across all metrics (fixed PRNG seeds in `traffic_generator.v`).
* **Hysteresis stability under load**: Mode switching drops cleanly past the congestion knee (`uniform`: `747 → 751 → 6 → 0`; `transpose`: `853 → 848 → 26 → 0`; `complement`: `958 → 140 → 0 → 0`; `hotspot`: `490 → 0 → 0 → 0`) and remains latched (`sw=0`, `pp50=0`) once saturated.
