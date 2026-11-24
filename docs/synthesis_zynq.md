# Zynq-7000 FPGA Synthesis, SoC Wrapper & Bitstream Report

This document records both the Out-of-Context (OOC) characterization of `noc_top` and the full Zynq-7000 SoC implementation (PS7 + AXI4-Lite/AXI3 slave + synthesizable PL traffic harness + bitstream) on `xc7z020clg400-1` (PYNQ-Z2 / Arty Z7-20) using Vivado 2026.1.

---

## 1. Phase 1 — Out-of-Context (OOC) Characterization

* **Tool**: Vivado `v2026.1` (64-bit, Build 6511674)
* **Target Device**: `xc7z020clg400-1` (Zynq-7000, `-1` speed grade; 53,200 Slice LUTs, 106,400 FFs, 140 BRAM36, 220 DSPs)
* **Flow**: Non-project OOC (`synth_ooc.tcl`, `make synth PART=xc7z020clg400-1`) with `10.000 ns` (`100 MHz`) clock constraint (`noc_top_ooc.xdc`), `ENABLE_STATS=1`.

| Metric | `baseline` (`SWITCH_POLICY=0`) | `nodrain` (`SWITCH_POLICY=1`) | `xy_only` (`XY_ONLY=1`) |
|---|---:|---:|---:|
| **Slice LUTs** (of 53,200) | 7,922 (14.89%) | 7,656 (14.39%) | 7,386 (13.88%) |
| **LUT as Logic** | 7,154 (13.45%) | 6,888 (12.95%) | 6,618 (12.44%) |
| **LUT as Distributed RAM** | 768 (4.41%) | 768 (4.41%) | 768 (4.41%) |
| **Slice Registers (FFs)** (of 106,400) | 1,781 (1.67%) | 1,423 (1.34%) | 1,755 (1.65%) |
| **Latches / BRAM / DSP** | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| **WNS (@ 100 MHz)** | -12.336 ns | -11.452 ns | -1.082 ns |
| **TNS** | -5,216.916 ns | -4,794.861 ns | -142.781 ns |
| **Failing Setup Endpoints** | 2,664 / 8,145 | 2,722 / 7,255 | 336 / 8,083 |
| **WHS** | +0.028 ns (0 failing) | +0.027 ns (0 failing) | +0.028 ns (0 failing) |
| **Post-Route $F_{\max}$** | **44.77 MHz** | **46.62 MHz** | **90.24 MHz** |
| **Total On-Chip Power** | 0.164 W | 0.175 W | 0.160 W |
| **Dynamic / Static Power** | 0.061 W / 0.103 W | 0.071 W / 0.104 W | 0.057 W / 0.103 W |

The OOC utilization and $F_{\max}$ on `xc7z020-1` closely track the Artix-7 `xc7a100t-1` results (~45–47 MHz for `baseline`/`nodrain` limited by the 15-stage `max16` comparator chain in `noc_top.v`, and ~90 MHz for `xy_only`).

---

## 2. Phase 2 — Zynq PS7 SoC Wrapper & Bitstream (`hysteroc_zynq_top`)

### 2.1 Architecture
To deploy `noc_top` onto a physical Zynq-7000 board without exceeding package IOB limits, [`fpga/zynq/hysteroc_zynq_top.v`](../fpga/zynq/hysteroc_zynq_top.v) wraps the NoC in three layers:
1. **`PS7` Hard Macro**: Supplies `FCLKCLK[0]` (constrained at **40 MHz / 25.000 ns** for clean positive timing closure without modifying `noc_top` RTL), `FCLKRESETN[0]`, and `MAXIGP0` (32-bit AXI3 master).
2. **`hysteroc_axi_lite`** ([`fpga/zynq/hysteroc_axi_lite.v`](../fpga/zynq/hysteroc_axi_lite.v)): AXI3/AXI4-Lite slave register interface mapped to `MAXIGP0`:
   * `0x00` (`RW`) `CTRL`: `[0]` `enable`, `[1]` `soft_rst_n` (default `1`), `[5:2]` `rate` (default `4`), `[6]` `hotspot`
   * `0x04` (`RO`) `STATUS`: `global_congestion`, `global_raw`, `ctrl_state`, `active_mode`, `req_mode`, `transition_busy`, `network_drained`, `drain_timeout`, `proto_err_any`, `alloc_err_any`
   * `0x08` (`RO`) `CYCLE_CNT`, `0x0C` (`RO`) `TRANSITIONS`, `0x10` (`RO`) `TOT_BLOCKED`, `0x14` (`RO`) `TOT_DRAIN`, `0x18` (`RO`) `PKT_RX_CNT`, `0x1C` (`RO`) `ROUTER_EMPTY`
3. **`hysteroc_pl_harness`** ([`fpga/zynq/hysteroc_pl_harness.v`](../fpga/zynq/hysteroc_pl_harness.v)): Synthesizable 16-node LFSR 4-flit wormhole packet generators (honoring `inject_block_req` / `inject_block_ack` / `src_empty`) and eager packet sinks, plus PYNQ-Z2 user LEDs (`led[3:0]` on `R14`, `P14`, `N16`, `M14` in [`fpga/zynq/zynq_pynq_z2.xdc`](../fpga/zynq/zynq_pynq_z2.xdc)).

### 2.2 Post-Route SoC Results (`make zynq-soc`)

| Metric | Value | Notes |
|---|---:|---|
| **Slice LUTs** (of 53,200) | 6,271 (11.79%) | 5,759 Logic + 512 LUTRAM (unused telemetry pruned) |
| **Slice Registers (FFs)** (of 106,400) | 2,151 (2.02%) | `noc_top`: 1,524; `u_harness`: 528; `u_hysteroc_axi`: 97 |
| **Latches / BRAM / DSP** | 0 / 0 / 0 | |
| **F7 Muxes** | 32 (0.12%) | |
| **WNS (@ 40 MHz)** | **+1.156 ns** | **0 failing setup endpoints** (of 9,051) |
| **WHS** | **+0.024 ns** | **0 failing hold endpoints** (of 9,051) |
| **WPWS** | **+11.250 ns** | 0 pulse-width violations |
| **DRC** | **0 Errors** | `write_bitstream` succeeded |
| **Total On-Chip Power** | 0.131 W | 0.025 W dynamic / 0.106 W static (PL estimate) |
| **Bitstream** | `fpga/build/zynq_soc/hysteroc_zynq.bit` | 3.9 MB |
