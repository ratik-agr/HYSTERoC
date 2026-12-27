# Noxim Benchmark — HYSTERoC v6

This report documents two complementary **v6-matched** evaluations on a **4×4 2D mesh** (`4`-flit packets, buffer depth `4` flits, `1` VC, `2,000`-cycle warmup + `20,000`-cycle measurement window, **0 errors** across all runs):

1. **Same-simulator Noxim sweep (840 runs, 3 seeds):** Implements `HYSTEROC_V6` and its ablations (`HYSTEROC_BASE`, `HYSTEROC_EWMA1T`, `HYSTEROC_RAW1T`) directly inside `davidepatti/noxim` (SystemC 3.0.2) alongside built-in `XY`, `ODD_EVEN`, and `DYAD 0.5` (`BUFFER_LEVEL`).
2. **Cross-simulator Verilator RTL vs. Noxim sweep (560 runs):** Compares actual synthesizable `HYSTERoC` RTL (`noc_top.v` in Verilator 5.032: `HY_XY`, `HY_V6`, `HY_DRAIN`, `HY_EWMA1T`, `HY_RAW1T`) against Noxim (`XY`, `ODD_EVEN`, `DYAD 0.5`).

All patch files, traffic tables, Verilator wrapper, scripts, raw CSVs, and plots live in [benchmarks/noxim/](../benchmarks/noxim/README.md).

---

## 1. Exact v6 Parameters Modeled

Every `HYSTEROC_V6` run matches `tb/env/test.sv` and [docs/experiments.md](experiments.md) §1 (Point 1′):

| Parameter | Value | Description |
|---|---|---|
| `XY_ONLY` | `0` | Dynamic switching enabled |
| `DUAL` / `USE_EWMA` | `1` / `1` | Dual-threshold hysteresis on EWMA (`α = 1/8`, `S_next = S - (S>>3) + C`) |
| `THIGH` / `TLOW` | `160` / `96` | Occupancy map `0..4 → 0, 64, 128, 192, 255` |
| `SWITCH_POLICY` | `1` | No-drain direct switch (`mode_switch_direct`, 1-cycle update) |
| `DET_VARIANT` | `2` | `oe_x21` column-balancing route (includes `x == src_x` turn exception) |
| `ADAPT_MARGIN` | `2` | Keep deterministic port unless another Odd–Even candidate has ≥ `2` fewer flits |
| Tie-break | `E → S → W → N` | Deterministic order matching `rtl/router/route_select.v` |
| Controller scope | **Global max** | One shared `active_mode` from the max of all 16 routers' EWMA estimates |

Traffic alignment:
* **Uniform:** random `dst != src`
* **Transpose:** `(x, y) → (y, x)` without diagonal self-traffic (`benchmarks/noxim/traffic/transpose_nodiag.txt`, matches RTL `pat = 2`)
* **Complement:** `(x, y) → (3-x, 3-y)` (`benchmarks/noxim/traffic/complement.txt`, matches RTL `pat = 3`)
* **Hotspot:** `25%` of packets to node `5 = (1, 1)` (`hot_pct = 64/256`, `-hs 5 0.25`)

> [!IMPORTANT]
> **Link-rate discovery:** An isolated 1-hop test (`0 → 1`) proved Noxim's alternating-bit handshake (`req`/`ack` on `clock.pos()`, `txProcess` before `rxProcess`) caps every link at **0.50 flits/cycle**, while HYSTERoC's registered `valid`/`ready` link moves **1.00 flit/cycle**. In cross-simulator tables, offered load and throughput are normalized by each simulator's own link rate (`ρ = offered / link_bw`). In the same-simulator Noxim sweep, every algorithm shares the identical `0.50` flit/cycle cap.

---

## 2. Same-Simulator Noxim 4×4 Results (840 runs, 3 seeds)

All 7 schemes ran in the same patched Noxim binary (`benchmarks/noxim/noxim_v6.patch`). `DYAD 0.5` triggers when neighbor occupancy `> 2` flits (i.e., `3` or `4`, matching `THIGH = 160` at occ `3 → 192`).

### 2.1 Peak normalized throughput (`thr_ip / 0.50`)

| Pattern | `XY` | `ODD_EVEN` | `DYAD_05` | `HYSTEROC_BASE` | **`HYSTEROC_V6`** | `V6` vs `XY` | `V6` vs `DYAD_05` |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Uniform** | 0.577 | 0.503 | 0.494 | **0.509** | 0.507 | −12.3% | **+2.5%** |
| **Transpose** | 0.360 | 0.437 | 0.412 | **0.501** | 0.468 | **+29.8%** | **+13.5%** |
| **Complement** | 0.410 | 0.275 | 0.275 | 0.284 | **0.344** | −16.1% | **+25.0%** |
| **Hotspot** | 0.255 | 0.245 | 0.245 | 0.246 | **0.248** | −2.8% | **+1.0%** |

`HYSTEROC_V6` outperforms `DYAD 0.5` on peak throughput across **all 4 traffic patterns** on identical simulator mechanics. Comparing `HYSTEROC_BASE` (`oe_fixed`, `ADAPT_MARGIN = 0`) against `HYSTEROC_V6` (`oe_x21`, `ADAPT_MARGIN = 2`) isolates the two contributions: EWMA + hysteresis drives the switching reduction (and peaks highest on transpose at `0.501`), while `oe_x21` + `ADAPT_MARGIN = 2` specifically protects **complement** (`0.344` vs `0.284`; latency `22.4` vs `726.3` cycles at `ρ = 0.30`).

### 2.2 Global mode switches / ping-pong (20,000 cycles, mean of 3 seeds)

Format: `global_switches (ping_pong_≤50cyc)`. `DYAD_05` counts flips of the global OR across all 16 routers' `inCongestion()` flags (directly analogous to HYSTERoC's global-max mode bit).

| Pattern | `ρ` | `HYSTEROC_V6` | `HYSTEROC_BASE` | `HYSTEROC_EWMA1T` | `HYSTEROC_RAW1T` | `DYAD_05` (Global OR) | `DYAD / V6` | Adapt% (`V6 / DYAD`) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Uniform | 0.10 | 59 (31) | 61 (31) | 266 (173) | 887 (766) | 765 (635) | **13.0×** | 2.2 / 9.2 |
| Uniform | 0.20 | 348 (234) | 362 (236) | 948 (850) | 1,718 (1,662) | 2,144 (2,098) | **6.2×** | 22.6 / 37.6 |
| Uniform | 0.30 | 365 (236) | 395 (258) | 944 (847) | 967 (856) | 2,040 (1,963) | **5.6×** | 69.5 / 73.9 |
| Transpose | 0.20 | 309 (185) | 348 (233) | 693 (572) | 1,351 (1,256) | 1,491 (1,392) | **4.8×** | 24.0 / 27.0 |
| Transpose | 0.30 | 354 (220) | 488 (350) | 727 (623) | 1,207 (1,101) | 1,660 (1,576) | **4.7×** | 65.6 / 70.8 |
| Complement | 0.20 | 418 (275) | 396 (259) | 1,009 (922) | 1,486 (1,400) | 1,080 (991) | **2.6×** | 47.0 / 84.9 |
| Hotspot | 0.10 | 161 (87) | 163 (86) | 430 (310) | 1,076 (963) | 1,044 (920) | **6.5×** | 10.4 / 17.9 |
| Hotspot | 0.20 | 83 (45) | 87 (50) | 185 (151) | 193 (169) | 461 (434) | **5.6×** | 91.4 / 91.3 |

### 2.3 Low-load latency (`ρ = 0.05`, `pir = 0.00625`)

| Pattern | `XY` | `ODD_EVEN` | `DYAD_05` | `HYSTEROC_BASE` | `HYSTEROC_V6` |
|---|---:|---:|---:|---:|---:|
| Uniform | 7.87 | 7.87 | 7.90 | 7.92 | **7.88** |
| Transpose | 9.21 | 8.98 | 9.11 | 9.29 | 9.31 |
| Complement | 10.68 | 10.67 | 11.16 | 11.05 | **10.65** |
| Hotspot | 7.85 | 7.80 | 7.84 | 7.90 | **7.86** |

### 2.4 Same-simulator plots

![Same-simulator Noxim throughput](../benchmarks/noxim/plots/nx_fig1_throughput.png)

![Same-simulator Noxim latency](../benchmarks/noxim/plots/nx_fig2_latency.png)

![Same-simulator Noxim switching bars](../benchmarks/noxim/plots/nx_fig3_switching.png)

---

## 3. Cross-Simulator Validation: Verilated `HYSTERoC v6` RTL vs. Noxim (560 runs)

This sweep validates the actual Verilog-2001 RTL (`HY_V6`, `HY_DRAIN` with `SWITCH_POLICY = 0`, `HY_XY`, `HY_EWMA1T`, `HY_RAW1T`, seed `1`) against Noxim (`XY`, `ODD_EVEN`, `DYAD 0.5`, seeds `1–3`) using normalized load `ρ = offered / link_bw`. All 560 runs finished with `0` packet integrity errors, `0` protocol/allocator errors, and `0` drain timeouts.

| Pattern | `HY_XY` | `HY_V6` (Δ vs XY) | `HY_DRAIN` (Δ vs XY) | `NX_XY` | `NX_OE` (Δ vs XY) | `NX_DYAD` (Δ vs XY) |
|---|---:|---:|---:|---:|---:|---:|
| **Uniform** | 0.5439 | 0.4961 (−8.8%) | 0.4983 (−8.4%) | 0.5774 | 0.5026 (−13.0%) | 0.4942 (−14.4%) |
| **Transpose** | 0.3500 | **0.4516 (+29.0%)** | 0.4126 (+17.9%) | 0.3605 | 0.4375 (+21.4%) | 0.4123 (+14.4%) |
| **Complement** | 0.5000 | **0.5000 (+0.0%)** | 0.4007 (−19.9%) | 0.4099 | 0.2746 (−33.0%) | 0.2752 (−32.8%) |
| **Hotspot** | 0.2579 | 0.2483 (−3.7%) | 0.2482 (−3.7%) | 0.2549 | 0.2452 (−3.8%) | 0.2455 (−3.7%) |

Global switching vs. Noxim `DYAD_G` (`20,000` cycles):
* **Uniform `ρ = 0.30`:** `431` (`HY_V6`) vs `2,040` (`DYAD_G`) — **4.7× fewer** (adaptive fraction `73.1%` vs `73.9%`)
* **Transpose `ρ = 0.30`:** `446` vs `1,660` — **3.7× fewer** (`70.9%` vs `70.8%`)
* **Complement `ρ = 0.20`:** `491` vs `1,080` — **2.2× fewer**
* **Hotspot `ρ = 0.20`:** `213` vs `461` — **2.2× fewer**

### 3.1 Cross-simulator plots

![Cross-simulator normalized throughput](../benchmarks/noxim/plots/fig1_throughput_vs_load.png)

![Cross-simulator mean packet latency](../benchmarks/noxim/plots/fig2_latency_vs_load.png)

![Cross-simulator switching bars](../benchmarks/noxim/plots/fig3_switching_comparison.png)

![Peak normalized throughput gain vs own XY](../benchmarks/noxim/plots/fig4_peak_gain_vs_xy.png)

---

## 4. Bursty (Markov-Modulated) Traffic Sweep (864 runs, 3 seeds)

To evaluate `HYSTERoC v6` beyond stationary Poisson injection, an exact constant-mean 2-state Markov-modulated (ON/OFF Gilbert–Elliott) sweep ran in patched Noxim across `L_ON ∈ {1, 2, 5, 10}` packets (`4–40` flits/burst), `ρ ∈ {0.10, 0.30, 0.50}`, all 4 traffic patterns, 6 schemes, and 3 seeds (`864` runs, `0` errors).

* **Switching stability:** `HYSTEROC_V6` cuts global mode switches by **3.5–13.0×** vs. `DYAD 0.5` across all pre-saturation points (`uniform ρ=0.30`: `5.6×` at `L=1` → **`6.8×`** at `L=10`; `transpose ρ=0.30`: `4.7×` → **`9.6×`**; `complement ρ=0.10`: `3.5–12.4×`; `hotspot ρ=0.10`: `4.6–6.5×`).
* **Burst throughput (`ρ = 0.50`):** `HYSTEROC_V6` outperforms `DYAD 0.5` by **+31.7% to +32.8%** on `complement`, **+2.8% to +6.0%** on `transpose` (**+17.8% to +19.3%** vs. `XY`), and **+0.6% to +2.6%** on `uniform`.

Full tables, plots, Markov parameter derivation, `GlobalTrafficTable` POR fix note, and ready-to-paste LaTeX snippet for `sections/results.tex`: [benchmarks/NOXIM_BURSTY_TRAFFIC_REPORT.md](../benchmarks/NOXIM_BURSTY_TRAFFIC_REPORT.md).

---

## 5. Caveats and Methodological Notes

1. **Saturated latency (cross-simulator):** `traffic_generator.v` uses a finite 64-packet source queue (`QPTR_W = 6`), which drops excess packets above saturation and caps measured latency around `500–1,100` cycles. Noxim's PE queue is unbounded, so its saturated latency grows linearly (`3,000–7,600` cycles). Compare latency strictly **below saturation** and throughput **above saturation**.
2. **Global vs. per-router switch counting:** `HYSTERoC v6` broadcasts a single global `active_mode` bit, whereas `DYAD` switches independently at each router. Table 2.2 reports global-OR flips for `DYAD` as the closest apples-to-apples metric; raw per-router flip counts (`DYAD router_flips`) are preserved in `benchmarks/noxim/results/*.csv`. Note that if a single global broadcast switch is multiplied by 16 routers, low-load per-router totals appear higher than `DYAD`'s localized flips.
3. **Cross-sim seeds:** The Verilator RTL sweep used `SEED = 1` (`8k–48k` packets per point over `20,000` cycles), while all Noxim runs averaged seeds `1, 2, 3`.
4. **Power entries:** `HYSTEROC_*` entries in `noxim_v6.patch` reuse Noxim's `DYAD` power constants solely to satisfy `Power::configureRouter`; energy numbers are not claimed as a synthesized HYSTERoC power model.
