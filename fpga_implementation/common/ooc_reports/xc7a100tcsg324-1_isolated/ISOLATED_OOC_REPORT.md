# Isolated Artix-7 OOC Synthesis Report — HYSTERoC v6

**Date:** 2026-12-27  
**Tool:** Vivado v2026.2 (64-bit, `synth_design -mode out_of_context`)  
**Target Part:** Digilent Arty A7-100T / Nexys A7-100T (`xc7a100tcsg324-1`)  
**Clock Constraint:** `14.286 ns` (`70 MHz`, `create_clock -name sysclk [get_ports clk]`) — all 4 configs meet timing (`WNS ≥ 0`, `0` failing endpoints)  
**Top Module:** [`noc_top_ooc_wrap.v`](../../scripts/noc_top_ooc_wrap.v) (synthesis-only wrapper disconnecting all status/debug/stat output ports; `rtl/top/noc_top.v` unmodified)  
**Script:** [`synth_ooc.tcl`](../../scripts/synth_ooc.tcl) (`-tclargs xc7a100tcsg324-1 14.286 "" isolated`)

---

## 1. Why Isolation Was Needed

In the original `noc_top` OOC sweep ([`../xc7a100tcsg324-1/summary.txt`](../xc7a100tcsg324-1/summary.txt)), debug/status output ports (`ewma_all`, `global_congestion`, `global_raw`, `network_drained`, `router_empty`, `fifo_occ_all`, etc.) forced Vivado to **retain** the 16 EWMA filters, both `max16` trees, and `drain_detector` even in `p0_xy_only` and `p4_conv_hybrid`. That inflated `p0_xy_only` by **`1,018` LUTs and `320` FFs**, hiding the true control-plane cost.

Wrapping `noc_top` in `noc_top_ooc_wrap.v` leaves all debug/status/statistics ports unconnected so Vivado prunes dead logic cleanly per configuration while keeping all functional data-plane ports (`inj_*`, `ej_*`) and required drain handshake ports (`inject_block_*`, `src_empty`).

---

## 2. Isolated OOC Results (`xc7a100tcsg324-1`, `ENABLE_STATS = 0`, `70 MHz` Timing-Closed)

| Config | LUTs | Δ vs `p0` | LUTRAM | FFs | Δ vs `p0` | BRAM / DSP | WNS (ns) | `Fmax` (MHz) | Δ `Fmax` vs `p0` | Power (W) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **`p0_xy_only`** | **6,062** | baseline | 768 | **1,071** | baseline | 0 / 0 | **+2.314** | **83.53** | baseline | **0.114** |
| **`p4_conv_hybrid`** | **6,281** | +219 (+3.6%) | 768 | **1,221** | +150 (+14.0%) | 0 / 0 | **+0.488** | **72.47** | −11.06 (−13.2%) | **0.122** |
| **`p1_hysteroc`** | **6,517** | +455 (+7.5%) | 768 | **1,396** | +325 (+30.3%) | 0 / 0 | **+0.266** | **71.33** | −12.20 (−14.6%) | **0.124** |
| **`p1p_nodrain_v6`** | **6,599** | **+537 (+8.9%)** | 768 | **1,357** | **+286 (+26.7%)** | 0 / 0 | **+2.299** | **83.42** | **−0.11 (−0.1%)** | **0.133** |

*All 4 configurations report **`WNS > 0` (`0` failing timing endpoints)**, `0` latches, `0` BRAMs, `0` DSPs, `0` critical warnings, and `0` errors. Power is vector-less OOC total on-chip power from `report_power` at `70 MHz`. (At an aggressive `10.000 ns` / `100 MHz` probe target, `LUTs`, `FFs`, and `Fmax` are identical; `p0_xy_only` and `p1p_nodrain_v6` also close timing cleanly at `80 MHz` / `12.500 ns`.)*

### Incremental Cost Breakdown
* **`HYSTERoC v6` vs. minimal XY (`p1p_nodrain_v6` − `p0_xy_only`):** `+537` LUTs (**+8.9%**), `+286` FFs (**+26.7%**), **`−0.11 MHz` (`−0.1%`) `Fmax`**, `+0.019 W` total power at `70 MHz`.
* **`HYSTERoC v6` vs. conventional raw single-threshold hybrid (`p1p_nodrain_v6` − `p4_conv_hybrid`):** `+318` LUTs (**+5.1%**), `+136` FFs (**+11.1%**), **`+10.95 MHz` (`+15.1%`) higher `Fmax`**.
* **`HYSTERoC v6` vs. drain-based `HYSTERoC` (`p1p_nodrain_v6` − `p1_hysteroc`):** `+82` LUTs (`oe_x21` + `ADAPT_MARGIN = 2`), **`−39` FFs** (`drain_detector` + `transition_controller` pruned, replaced by `mode_switch_direct`), **`+12.09 MHz` (`+17.0%`) higher `Fmax`**.

---

## 3. Before vs. After Debug-Port Pruning

| Config | Unpruned LUTs (`noc_top`) | Isolated LUTs (`wrap`) | Pruned LUTs | Unpruned FFs | Isolated FFs | Pruned FFs |
|---|---:|---:|---:|---:|---:|---:|
| `p0_xy_only` | 7,080 | **6,062** | **−1,018 (−14.4%)** | 1,391 | **1,071** | **−320 (−23.0%)** |
| `p4_conv_hybrid` | 7,090 | **6,281** | **−809 (−11.4%)** | 1,397 | **1,221** | **−176 (−12.6%)** |
| `p1_hysteroc` | 7,096 | **6,517** | **−579 (−8.2%)** | 1,397 | **1,396** | −1 (−0.1%) |
| `p1p_nodrain_v6` | 6,885 | **6,599** | **−286 (−4.2%)** | 1,359 | **1,357** | −2 (−0.1%) |

---

## 4. Ready-to-Paste LaTeX Snippet (`sections/results.tex`)

```latex
\begin{table}[t]
\centering
\caption{Isolated out-of-context Vivado 2026.2 synthesis on Artix-7 (\texttt{xc7a100tcsg324-1}, 14.286~ns / 70~MHz target, \texttt{ENABLE\_STATS=0}) using \texttt{noc\_top\_ooc\_wrap.v} with all status/debug ports disconnected so unused control logic is pruned per configuration. All four designs meet timing (\texttt{WNS > 0}, 0 failing endpoints), using 768 LUTRAM, 0 BRAM, and 0 DSP.}
\label{tab:ooc_isolated}
\small
\begin{tabular}{l r r r r r}
\toprule
Configuration & LUTs ($\Delta$ vs.\ XY) & FFs ($\Delta$ vs.\ XY) & WNS (ns) & $F_{\max}$ (MHz) & Power (W) \\
\midrule
\texttt{p0\_xy\_only}     & 6{,}062 (---)            & 1{,}071 (---)          & $+$2.314 & 83.53 & 0.114 \\
\texttt{p4\_conv\_hybrid} & 6{,}281 (+219, +3.6\%)   & 1{,}221 (+150, +14.0\%)& $+$0.488 & 72.47 & 0.122 \\
\texttt{p1\_hysteroc}     & 6{,}517 (+455, +7.5\%)   & 1{,}396 (+325, +30.3\%)& $+$0.266 & 71.33 & 0.124 \\
\texttt{p1p\_nodrain\_v6} & 6{,}599 (+537, +8.9\%)   & 1{,}357 (+286, +26.7\%)& $+$2.299 & 83.42 & 0.133 \\
\bottomrule
\end{tabular}
\end{table}
```

## 5. Reproduction

```bash
vivado -mode batch -nojournal \
  -log fpga_implementation/common/ooc_reports/xc7a100tcsg324-1_isolated/ooc_vivado.log \
  -source fpga_implementation/common/scripts/synth_ooc.tcl \
  -tclargs xc7a100tcsg324-1 14.286 "" isolated
```
