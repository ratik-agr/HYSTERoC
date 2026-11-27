# Zynq-7000 FPGA Synthesis, SoC Wrapper & Bitstream Report

This document records both the Out-of-Context (OOC) characterization of `noc_top` and the full Zynq-7000 SoC implementation (PS7 + AXI4-Lite/AXI3 slave + synthesizable PL traffic harness + bitstream) on `xc7z020clg400-1` (PYNQ-Z2 / Arty Z7-20) using Vivado 2026.1.

---

## 1. Phase 1 — Out-of-Context (OOC) Characterization

* **Tool**: Vivado `v2026.1` (64-bit, Build 6511674)
* **Target Device**: `xc7z020clg400-1` (Zynq-7000, `-1` speed grade; 53,200 Slice LUTs, 106,400 FFs, 140 BRAM36, 220 DSPs)
* **Flow**: Non-project OOC (`synth_ooc.tcl`, `make synth PART=xc7z020clg400-1`) with `10.000 ns` (`100 MHz`) clock constraint (`noc_top_ooc.xdc`), `ENABLE_STATS=1`.

| Metric | `baseline` (`SWITCH_POLICY=0`) | `nodrain` (`SWITCH_POLICY=1`) | `xy_only` (`XY_ONLY=1`) |
|---|---:|---:|---:|
| **Slice LUTs** (of 53,200) | 7,919 (14.89%) | 7,672 (14.42%) | 7,378 (13.87%) |
| **LUT as Logic** | 7,151 (13.44%) | 6,904 (12.98%) | 6,610 (12.42%) |
| **LUT as Distributed RAM** | 768 (4.41%) | 768 (4.41%) | 768 (4.41%) |
| **Slice Registers (FFs)** (of 106,400) | 1,785 (1.68%) | 1,428 (1.34%) | 1,754 (1.65%) |
| **Latches / BRAM / DSP** | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| **WNS (@ 100 MHz)** | -4.386 ns | -2.714 ns | -0.950 ns |
| **TNS** | -3,150.910 ns | -2,515.976 ns | -103.628 ns |
| **Failing Setup Endpoints** | 2,296 / 8,149 | 2,391 / 7,260 | 222 / 8,082 |
| **WHS** | +0.027 ns (0 failing) | +0.027 ns (0 failing) | +0.038 ns (0 failing) |
| **Post-Route $F_{\max}$** | **69.51 MHz** | **78.65 MHz** | **91.32 MHz** |

The OOC utilization and $F_{\max}$ on `xc7z020-1` closely track Artix-7 `xc7a100t-1` (~70–79 MHz for `baseline`/`nodrain` with the 4-stage `max16` tree in `noc_top.v`, and ~91 MHz for `xy_only`).

### 1.1 `max16` 4-Stage Comparator Tree Impact (Before vs. After)
Rewriting `max16` in `rtl/top/noc_top.v` from a 15-stage sequential loop to a cycle-exact 4-stage balanced binary tree (`8 → 4 → 2 → 1`) improved Zynq OOC timing as follows:
* **`baseline`**: `44.77 MHz` (`WNS = -12.336 ns`) → **`69.51 MHz`** (`WNS = -4.386 ns`, **+55.3%**)
* **`nodrain`**: `46.62 MHz` (`WNS = -11.452 ns`) → **`78.65 MHz`** (`WNS = -2.714 ns`, **+68.7%**)
* **`xy_only`**: `90.24 MHz` (`WNS = -1.082 ns`) → **`91.32 MHz`** (`WNS = -0.950 ns`)

---

## 2. Phase 2 — Zynq PS7 SoC Wrapper & Bitstream (`hysteroc_zynq_top`)

### 2.1 Architecture
To deploy `noc_top` onto a physical Zynq-7000 board without exceeding package IOB limits, [`fpga/zynq/hysteroc_zynq_top.v`](../fpga/zynq/hysteroc_zynq_top.v) wraps the NoC in three layers:
1. **`PS7` Hard Macro**: Supplies `FCLKCLK[0]` (constrained at **40 MHz / 25.000 ns** for clean positive timing closure), `FCLKRESETN[0]`, and `MAXIGP0` (32-bit AXI3 master).
2. **`hysteroc_axi_lite`** ([`fpga/zynq/hysteroc_axi_lite.v`](../fpga/zynq/hysteroc_axi_lite.v)): AXI3/AXI4-Lite slave register interface mapped to `MAXIGP0`:
   * `0x00` (`RW`) `CTRL`: `[0]` `enable`, `[1]` `soft_rst_n` (default `1`), `[5:2]` `rate` (default `4`), `[6]` `hotspot`
   * `0x04` (`RO`) `STATUS`: `global_congestion`, `global_raw`, `ctrl_state`, `active_mode`, `req_mode`, `transition_busy`, `network_drained`, `drain_timeout`, `proto_err_any`, `alloc_err_any`
   * `0x08` (`RO`) `CYCLE_CNT`, `0x0C` (`RO`) `TRANSITIONS`, `0x10` (`RO`) `TOT_BLOCKED`, `0x14` (`RO`) `TOT_DRAIN`, `0x18` (`RO`) `PKT_RX_CNT`, `0x1C` (`RO`) `ROUTER_EMPTY`
3. **`hysteroc_pl_harness`** ([`fpga/zynq/hysteroc_pl_harness.v`](../fpga/zynq/hysteroc_pl_harness.v)): Synthesizable 16-node LFSR 4-flit wormhole packet generators (honoring `inject_block_req` / `inject_block_ack` / `src_empty`) and eager packet sinks, plus PYNQ-Z2 user LEDs (`led[3:0]` on `R14`, `P14`, `N16`, `M14` in [`fpga/zynq/zynq_pynq_z2.xdc`](../fpga/zynq/zynq_pynq_z2.xdc)).

### 2.2 Post-Route SoC Results (`make zynq-soc`)

| Metric | Value | Notes |
|---|---:|---|
| **Slice LUTs** (of 53,200) | 6,335 (11.91%) | 5,823 Logic + 512 LUTRAM (unused telemetry pruned) |
| **Slice Registers (FFs)** (of 106,400) | 2,151 (2.02%) | `noc_top`: 1,524; `u_harness`: 528; `u_hysteroc_axi`: 97 |
| **Latches / BRAM / DSP** | 0 / 0 / 0 | |
| **F7 Muxes** | 32 (0.12%) | |
| **WNS (@ 40 MHz)** | **+6.901 ns** | **0 failing setup endpoints** (of 9,051) |
| **WHS** | **+0.035 ns** | **0 failing hold endpoints** (of 9,051) |
| **WPWS** | **+11.250 ns** | 0 pulse-width violations |
| **DRC** | **0 Errors** | `write_bitstream` succeeded |
| **Total On-Chip Power** | 0.131 W | 0.025 W dynamic / 0.106 W static (PL estimate) |
| **Bitstream** | `fpga/build/zynq_soc/hysteroc_zynq.bit` | 3.9 MB |
