# Experiments — Evaluation Protocol

This document defines the evaluation methodology for HYSTERoC. Follow this protocol to produce comparable experimental results across different runs.

---

## 1. Configuration points

Evaluate the complete ablation matrix for all reported experimental data. All entry points (`noc_top.v`, `noc_router.v`, `route_select.v`, `tb/env/test.sv`, `tb/env/hy_sva.sv`, and `scripts/run_uvm.sh`) now default to the v6 no-drain baseline: `SWITCH_POLICY=1, DET_VARIANT=2, ADAPT_MARGIN=2` (Point 1′). Always label reported tables with the exact RTL version, parameters, simulator, and seed count (legacy Point 0–4 drain-and-switch ablations remain selectable by overriding `SWITCH_POLICY=0, DET_VARIANT=0, ADAPT_MARGIN=0`).

| # | Name | `DUAL` | `USE_EWMA` | Thresholds | `SWITCH_POLICY` | Evaluation Purpose |
|---|---|---|---|---|---|---|
| 0 | XY reference | — | — | `XY_ONLY=1` | 0 | Baseline deterministic routing without adaptation. |
| 1 | **HYSTERoC** | 1 | 1 | THIGH=160, TLOW=96 | 0 | The proposed hysteresis architecture. |
| 2 | Ablation B | 1 | 0 | THIGH=160, TLOW=96 | 0 | Dual thresholds on raw signals (isolates filtering). |
| 3 | Ablation A | 0 | 1 | THRESH_SINGLE=128 | 0 | Single threshold on filtered signals (isolates hysteresis). |
| 4 | Conventional hybrid | 0 | 0 | THRESH_SINGLE=128 | 0 | Conventional hybrid baseline. |
| 1′ | HYSTERoC no-drain | 1 | 1 | THIGH=160, TLOW=96 | 1 | FPGA-friendly variant without drain delays (`DET_VARIANT` = 0, 1, 2). |

Comparison objectives:
* Compare **Point 1 against Point 4** to demonstrate the primary benefit of HYSTERoC.
* Compare **Point 1 against Point 2** to evaluate EWMA filter performance.
* Compare **Point 1 against Point 3** to evaluate the dual-threshold hysteresis band.
* Report **Point 1′** separately to show the throughput benefit of the no-drain variant.

---

## 2. Workloads

| Workload | Options and Flags | Purpose |
|---|---|---|
| Uniform | `--pat 0` with load sweep | Measures baseline sustained traffic. |
| Hotspot | `--pat 1` | Exercises maximum congestion detection across nodes. |
| Transpose | `--pat 2` | Measures structured permutation traffic. |
| Complement | `--pat 3` | Stresses longest-path routing in the mesh. |
| Neighbour | `--pat 4` | Evaluates single-hop nearest-neighbour traffic. |
| Oscillating (square wave) | `hy_oscillate_test --load 400 --cycles 300` | Tests ping-pong reduction under oscillating congestion. |
| Phased (low → high → low) | `hy_phased_test --load 350` | Tests transitions across hysteresis thresholds in both directions. |
| Load sweep | `hy_compare_test --lo 100 --hi 350 --step 25 --dwell 2000` | Measures latency and throughput across offered load levels. |
| All patterns | `hy_patterns_all_test --load 250` | Verifies stability across all traffic patterns. |
| Zero load | `hy_zero_load_test` | Confirms minimum latency equals `distance + 4`. |

Specify loads in units of per-mille flits per node per cycle (`--load 400` equals 0.4 flits/node/cycle).

---

## 3. Reported metrics (`performance_monitor`)

Record these metrics from the `performance_monitor` module:

| Metric | Signal Name | Description |
|---|---|---|
| Completed switches | `w_switches` (`w_to_adapt`, `w_to_xy`) | Total count of completed mode transitions. |
| Ping-pong events | `w_pp0` to `w_pp3` | Switches occurring within 50, 100, 200, or 400 cycles of previous switch. |
| Dwell time | `w_dwell_sum`, `min`, `max` | Duration the network remains in a mode before switching. |
| Blocked cycles | `w_blocked` | Cycles during which `inject_block_req` is asserted. |
| Blocked fraction | `w_blocked / measure` | Proportion of measurement window lost to drain blocks. |
| Drain duration | `drain_cnt`, `sum`, `min`, `max` | Cycles needed to drain all packets before switching. |
| Packet latency | `w_lat_*` | Mean, standard deviation, and maximum total and network latency. |
| Delivered throughput | `w_ej_flits` | Flits accepted at ejection sinks within measurement window. |
| Stall watchdog | `stall_max` | Maximum consecutive cycles with in-flight packets and zero deliveries. |

Always calculate rate-relative values:
* Switches per 1,000 delivered packets.
* Injection-blocked time fraction.
* Ping-pong events per 1,000 mode switches.

---

## 4. Statistical methodology

* Execute each configuration with **at least three distinct random seeds**. Report mean values and error ranges. Single-seed sweeps are preliminary and must be labelled as such.
* Exclude the warmup period from all reported statistics. Measure only during the configured measurement window.
* For oscillating workloads, log the congestion trajectories (`global_congestion` and `global_raw`) to show band crossings.

---

## 5. Reproducibility checklist

Include these details in all reported experiment summaries:
- [ ] Git commit SHA and status of working tree.
- [ ] Simulator version and synthesis/compilation flags.
- [ ] Top-level parameters (`policy`, `det`, `dual`, `ewma`, `thigh`, `tlow`).
- [ ] Test name and all plusarg parameters (`+HY_LOAD=`, `+HY_CYCLES=`, `+HY_PAT=`).
- [ ] Random seed values, warmup length, and measurement length.
- [ ] Raw performance counter values from `performance_monitor`.
- [ ] Status of watchdog alerts or error indicators.

---

## 6. Evaluation success criteria

A successful experimental evaluation must show:
1. **Fewer switches and fewer ping-pong events** for HYSTERoC compared to the conventional hybrid baseline at equal or better latency and throughput.
2. **Predictable ablation trends**: Point 2 and Point 3 must perform between Point 1 and Point 4.
3. **No-drain efficiency**: Point 1′ must eliminate drain delays while maintaining safe packet routing.
4. **Safe timeout recovery**: The watchdog test must transition cleanly to `ERROR` without deadlock when sources stall.

---

## 7. Experimental results (simulation)

This section summarizes simulation results collected under no-drain switching (`SWITCH_POLICY = 1`). Hardware synthesis results are not included here.

### 7.1 v6 fixed-load comparison (Verilator, 60,000 cycles)

* **Setup**: v6 baseline (`SWITCH_POLICY = 1`, `DET_VARIANT = 2`, `ADAPT_MARGIN = 2`), comparing hysteresis (`160/96`), EWMA single threshold (`128`), and raw single threshold (`128`). Cases where all three controllers switch once and stay adaptive (hotspot, and load ≥ 0.60) are omitted.

| Pattern | Load | Mode Changes (Raw / EWMA / Hyst) | Min Gap, Cycles (Raw / EWMA / Hyst) | Accepted Throughput | Mean Latency, Cycles (Raw / EWMA / Hyst) |
|---|---:|---|---|---|---|
| Uniform | 0.30 | 2,585 / 3,717 / 1,175 | 1 / 1 / 5 | 0.299 | 11.87 / 11.90 / 11.89 |
| Uniform | 0.45 | 15 / 103 / 3 | 1 / 1 / 12 | 0.443 | 18.27 / 18.27 / 18.27 |
| Transpose | 0.30 | 3,901 / 3,041 / 1,385 | 1 / 1 / 6 | 0.224 | 12.65 / 12.84 / 12.86 |
| Transpose | 0.45 | 75 / 99 / 25 | 1 / 1 / 9 | 0.333 | 18.43 / 18.44 / 18.44 |
| Complement | 0.30 | 515 / 1,086 / 206 | 1 / 1 / 7 | 0.299 | 15.44 / 15.44 / 15.44 |

Across all 48 runs (4 patterns × 4 loads × 3 controllers), hysteresis cuts mode changes by **2.2–5×** vs. raw single threshold and **2.2–34×** vs. EWMA single threshold, with throughput within `0.004` flits/node/cycle, mean latency within `2%`, and `0` errors.

### 7.2 Threshold sensitivity (preliminary, seed 1, `200–800` ramp)

| Pattern | `160/96` Switches | `192/128` Switches | `224/160` Switches | Accepted Throughput |
|---|---:|---:|---:|---|
| Transpose | 228 | 224 | 126 (−45%) | 0.316 |
| Complement | 134 | 87 | 60 (−55%) | 0.338–0.339 |
| Bit-reversal | 248 | 256 | 172 (−31%) | 0.322–0.329 |

Raising thresholds to `224/160` cuts mode changes by 31–55% with throughput within `0.01` flits/node/cycle and latency within `0.4` cycles; multi-seed tuning is still required.

### 7.3 Simulation comparison with DyAD (indicative)

Compared against published DyAD (Hu and Marculescu, DAC 2004: 6×6 mesh, 5-flit packets, C++ simulator), HYSTERoC v6 (4×4 mesh, 4-flit packets, Verilator, 60,000 cycles, saturation load `0.80` / low load `0.30`) is evaluated by each design's gain over its own XY baseline:
* **Transpose (saturation)**: v6 gains **+28.5%** throughput (`0.340 → 0.437` flits/node/cycle) and **−20%** latency (`47.98 → 38.33` cycles); DyAD reports **+61.7%** throughput.
* **Uniform (saturation)**: Both lose to XY (v6: **−8.0%** throughput, **+16%** latency).
* **Hotspot (saturation)**: v6 loses **−4.3%** throughput (`+13%` latency), whereas DyAD reports a gain (open item).
* **Complement (saturation)**: v6 matches XY throughput (`0.499`, `+9%` latency).
* **Low-load latency**: Both match deterministic routing closely (v6: Uniform `+1.6%`, Complement `+3.6%`, Transpose `−21%`).

### 7.4 Same-simulator Noxim v6 benchmark (`4×4`, 840 runs, 3 seeds)

Full methodology, tables, raw data, and plots are in [docs/noxim_benchmark.md](noxim_benchmark.md) and [benchmarks/noxim/](../benchmarks/noxim/README.md). `HYSTEROC_V6` (`oe_x21`, `ADAPT_MARGIN = 2`, EWMA `α = 1/8`, `160/96`, global max, deterministic `E→S→W→N` tie-break) was patched directly into `davidepatti/noxim` alongside `HYSTEROC_BASE` (`oe_fixed`, margin `0`), `HYSTEROC_EWMA1T`, `HYSTEROC_RAW1T`, `XY`, `ODD_EVEN`, and `DYAD 0.5`:

* **Peak throughput vs. `DYAD 0.5`:** `HYSTEROC_V6` wins across all 4 patterns — Uniform **+2.5%**, Transpose **+13.5%** (**+29.8%** vs. XY), Complement **+25.0%**, Hotspot **+1.0%**.
* **Global mode switches (`20,000` cycles, mean of 3 seeds):** `HYSTEROC_V6` cuts global flips vs. `DYAD 0.5` (global OR) by **5.6×** (Uniform `ρ = 0.30`: `365` vs `2,040`), **4.7×** (Transpose `ρ = 0.30`: `354` vs `1,660`), **2.6×** (Complement `ρ = 0.20`: `418` vs `1,080`), and **5.6×** (Hotspot `ρ = 0.20`: `83` vs `461`).
* **Low-load latency (`ρ = 0.05`):** Matches `XY` within `0.01–0.10` cycles across all 4 patterns.
* **Ablation insight:** `HYSTEROC_BASE` matches `V6`'s switching reduction (and peaks highest on Transpose at `0.501` normalized), isolating EWMA + hysteresis as the ping-pong fix while `oe_x21` + `ADAPT_MARGIN = 2` protects Complement.

### 7.5 Cross-simulator validation: Verilated RTL vs. Noxim (560 runs)

Comparing synthesizable `noc_top.v` (`HY_V6`, `HY_DRAIN`, `HY_XY`, `HY_EWMA1T`, `HY_RAW1T`) in Verilator 5.032 against Noxim (`XY`, `ODD_EVEN`, `DYAD 0.5`) normalized by each simulator's own link cap (`1.00` flit/cycle valid/ready vs. `0.50` flit/cycle ABP) confirms the same trends with `0` errors: `HY_V6` cuts global switches **2.2–4.7×** at mid-load, gains **+29.0%** over XY on Transpose (vs. `+14.4%` for `DYAD 0.5`), and holds **0.500** normalized throughput on Complement (vs. `0.275` for `DYAD 0.5` / `ODD_EVEN` and `0.401` for `HY_DRAIN`). See [docs/noxim_benchmark.md](noxim_benchmark.md) §3–4 for full tables and finite-queue caveats.

### 7.6 Multi-seed & low/mid/high load Verilator `v6` RTL sweep (63 runs, 0 errors)

Full raw logs and scripts are in [benchmarks/v6_multiseed/](../benchmarks/v6_multiseed/README.md) (`5` seeds on `uniform`, `transpose`, `hotspot`; `3` seeds on `complement`, `neighbour`; `2,000` warmup + `20,000` measured cycles). Automated UVM runner: `scripts/run_v6_multiseed.sh`.

| Pattern | Load | Seeds | Throughput (mean ± SD, f/n/c) | Mean Latency (cycles) | Switches / 20k cyc | Errors |
|---|---:|---:|---|---:|---:|---:|
| `uniform` | 0.10 | 5 | `0.1000 ± 0.0004` | `9.4 ± 0.0` | `40.8 ± 6.6` | 0 |
| `uniform` | 0.30 | 5 | `0.2997 ± 0.0007` | `11.9 ± 0.0` | `394.2 ± 22.4` | 0 |
| `uniform` | 0.60 | 5 | `0.4973 ± 0.0025` | `492.5 ± 9.7` | `0.0 ± 0.0` | 0 |
| `transpose` | 0.10 | 5 | `0.0747 ± 0.0009` | `10.0 ± 0.0` | `38.0 ± 9.2` | 0 |
| `transpose` | 0.30 | 5 | `0.2240 ± 0.0013` | `13.0 ± 0.1` | `454.0 ± 22.4` | 0 |
| `transpose` | 0.60 | 5 | `0.4164 ± 0.0024` | `257.6 ± 5.8` | `0.0 ± 0.0` | 0 |
| `hotspot` | 0.10 | 5 | `0.1000 ± 0.0004` | `9.7 ± 0.1` | `174.0 ± 23.7` | 0 |
| `hotspot` | 0.30 | 5 | `0.2259 ± 0.0003` | `752.3 ± 27.3` | `0.0 ± 0.0` | 0 |
| `hotspot` | 0.60 | 5 | `0.2459 ± 0.0042` | `1037.1 ± 9.6` | `0.0 ± 0.0` | 0 |
| `complement` | 0.10 | 3 | `0.1000 ± 0.0006` | `10.8 ± 0.0` | `70.0 ± 10.4` | 0 |
| `complement` | 0.30 | 3 | `0.2994 ± 0.0005` | `15.6 ± 0.1` | `80.7 ± 9.2` | 0 |
| `complement` | 0.60 | 3 | `0.5000 ± 0.0000` | `516.3 ± 1.9` | `0.0 ± 0.0` | 0 |
| `neighbour` | 0.10 | 3 | `0.1000 ± 0.0006` | `7.8 ± 0.0` | `0.0 ± 0.0` | 0 |
| `neighbour` | 0.30 | 3 | `0.2993 ± 0.0005` | `8.7 ± 0.0` | `0.0 ± 0.0` | 0 |
| `neighbour` | 0.60 | 3 | `0.5981 ± 0.0040` | `13.5 ± 0.1` | `0.0 ± 0.0` | 0 |

Cycle-by-cycle `v6` congestion and mode-switch trace (800 post-warmup cycles at `0.30` f/n/c, raw CSVs in [benchmarks/v6_multiseed/traces/](../benchmarks/v6_multiseed/traces/)):

![HYSTERoC v6 cycle-by-cycle hysteresis trace](../benchmarks/v6_multiseed/traces/fig_hysteresis_trace.png)
