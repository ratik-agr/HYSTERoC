# Changelog — HYSTERoC

This document records the version history of the HYSTERoC project. Entries appear in reverse chronological order.

---

## v6.3 — Strict v6 Defaults and CI Fix

- **Aligned all defaults to v6**: Updated `noc_top.v`, `noc_router.v`, `route_select.v`, `hy_sva.sv`, and `scripts/run_uvm.sh` to default to `SWITCH_POLICY = 1`, `DET_VARIANT = 2` (`DET_OE = 3`, `oe_x21`), and `ADAPT_MARGIN = 2`. Legacy `v1` drain-and-switch and ablation modes remain selectable via parameter/CLI overrides.
- **CI fix**: Changed `Makefile` `sim-rtl` from `@sim/*.f` to `-f sim/*.f` for Icarus Verilog compatibility.
- **Docs**: Updated parameter-default notes in `README.md` and `docs/experiments.md`. Historical `v2` tables remain explicitly labeled as `v2 RTL`.
- **Architecture diagram**: Added `docs/images/hysteroc_architecture.png` and embedded it in `README.md` and `docs/architecture.md`. Also aligned `ADAPT_MARGIN` default text in `docs/architecture.md` to `m = 2` (v6).
- **FPGA baseline reports**: Added `p4_nodrain_raw_single/` reference bitstreams and timing/utilization reports under `fpga_implementation/arty/board_files/` and `fpga_implementation/z2/board_files/` for direct hardware overhead comparison against `v6`.
- **v6-only results**: Removed legacy `v2` Xcelium run tables from `docs/verification.md` (§8.1) and `docs/experiments.md` (renumbered §7.1–7.5). Re-ran the full **18/18 applicable UVM test suite on `v6` RTL** in Cadence Xcelium 25.03 (EDA Playground, 27 Dec 2026): all 18 passed with `0` warnings, `0` errors, `0` fatals, and `0` SVA failures (`hy_regress_test`: 68/71 applicable `[COV_HOLES]` bins hit).
- **Multi-seed & low/mid/high load automation**: Added `scripts/run_v6_multiseed.sh` (UVM: 3 seeds standard, 5 seeds × `0.10/0.30/0.60` on uniform/transpose/hotspot, with log collection) and `benchmarks/v6_multiseed/` (63 executed Verilator `v6` RTL runs, `0` errors, all individual `.log` files + `results.csv` + `summary.json`, documented in `docs/experiments.md` §7.6).
- **Arty A7-100T OOC & full Vivado reports**: Generated `xc7a100tcsg324-1` OOC reports (`p0_xy_only`, `p4_conv_hybrid`, `p1_hysteroc`, `p1p_nodrain_v6` at `82.30 MHz` / `6,885` LUTs / `1,359` FFs / `0.164 W`, plus `p1p_nodrain_v6_synth.dcp`, `summary.txt`, `ooc_vivado.log`) and full Arty A7 `v6` reports (`impl_util_hier.rpt`, `impl_timing_paths.rpt`, `impl_power.rpt` `0.259 W`, `impl_drc.rpt`, `post_synth.dcp`, `post_route.dcp`, `vivado_arty_v6.log`).
- **Xcelium functional coverage closure**: Re-ran `hy_regress_test` with `-coverage functional -covoverwrite` on EDA Playground (`COVNSM` resolved): `pkt 100.0%`, `hop 100.0%`, `cfg 100.0%`, `dir 100.0%`, `net 87.8%`, `ctrl 70.6%` (`68/71` applicable `[COV_HOLES]` bins). Updated `tb/UVM_V6_REGRESSION_REPORT.md`, `docs/verification.md`, and `README.md`.
- **License update**: Relicensed repository from MIT License to **Apache License 2.0** (`LICENSE`, `README.md`).
- **Bursty (Markov-modulated) Noxim `v6` sweep**: Added `benchmarks/noxim/bursty/` (864 constant-mean 2-state ON/OFF Gilbert–Elliott runs across `L_ON = 1, 2, 5, 10` pkts, `ρ = 0.10/0.30/0.50`, 4 patterns, 6 schemes, 3 seeds, with explicit 4-column `src dst R Q` traffic tables fixing Noxim's `GlobalTrafficTable` `por=pir` quirk, raw CSV/JSON, and 3 PNG plots) and `benchmarks/NOXIM_BURSTY_TRAFFIC_REPORT.md` (including ready-to-paste LaTeX table for `sections/results.tex`). Updated `benchmarks/README.md`, `benchmarks/noxim/README.md`, `docs/noxim_benchmark.md`, and `README.md`.
- **Isolated Artix-7 OOC baseline re-synthesis**: Added synthesis-only wrapper `fpga_implementation/common/scripts/noc_top_ooc_wrap.v` (disconnecting debug/status/stat output ports so Vivado prunes dead control logic), extended `synth_ooc.tcl` with `isolated` mode + power/DRC reporting, and ran Vivado 2026.2 on `xc7a100tcsg324-1` at `14.286 ns` (`70 MHz`, all 4 configs `WNS > 0`, `0` failing endpoints) (`fpga_implementation/common/ooc_reports/xc7a100tcsg324-1_isolated/`, report `ISOLATED_OOC_REPORT.md`). True overhead of `p1p_nodrain_v6` vs. pruned `p0_xy_only`: `+537` LUTs (`+8.9%`), `+286` FFs (`+26.7%`), `83.42` vs. `83.53 MHz` (`−0.1%`), `+0.019 W`.

---

## v6.2 — v6-Matched Noxim & Verilator Benchmark Suite

- **Noxim extension (`benchmarks/noxim/noxim_v6.patch`)**: Added `HYSTEROC_V6` (global max EWMA `α = 1/8`, `THIGH/TLOW = 160/96`, `oe_x21`, `ADAPT_MARGIN = 2`, deterministic `E→S→W→N` tie-break) plus ablations `HYSTEROC_BASE`, `HYSTEROC_EWMA1T`, `HYSTEROC_RAW1T`, and mode-switch counters for `DYAD`.
- **Reproducible sweeps and plots (`benchmarks/noxim/`)**: Added RTL-matched traffic tables (`transpose_nodiag.txt`, `complement.txt`), Verilator wrapper (`hy_wrap.v`, `sim_main.cpp`), sweep/analysis scripts, CSV/JSON results (`840` same-sim Noxim runs + `560` cross-sim Verilator vs. Noxim runs, `0` errors), and 7 PNG figures.
- **Documentation**: Added `docs/noxim_benchmark.md` and `benchmarks/noxim/README.md`; updated `README.md` and `docs/experiments.md` (§7.5–7.6).

---

## v6.1 — Repository Restructure and Documentation Upgrade

- **Layout reorganization**: Separated the codebase into modular directories:
  * `rtl/`: Divided into `common/`, `router/`, `control/`, `top/`, and `bench/`.
  * `tb/`: Divided into `iface/`, `pkg/`, `agents/`, `seq/`, `env/`, and `tests/`.
  * Updated include paths across build scripts (`-I rtl/common -I rtl/router ...`).
  * Renamed `hysteroc_defs.vh` to `hysteroc.vh`.
  * Added missing `noc_router.v` include to `rtl/design.sv`.
- **Documentation**:
  * Rewrote all repository documentation in 50% ASD-STE100 technical style.
  * Added `docs/faq.md` and `docs/glossary.md`.
  * Updated `README.md`, `docs/architecture.md`, `docs/verification.md`, `docs/experiments.md`, `docs/fpga.md`, and `DECISIONS.md`.
  * Added UVM regression, block-level test, minimum-dwell, deadlock-check, and simulation comparison results to `docs/verification.md`, `docs/experiments.md`, and `README.md`.
  * Updated license to standard MIT License.
- **Build and verification scripts**:
  * Maintained compile file lists in `sim/` (`hysteroc.f`, `hysteroc_bench.f`, `hysteroc_tb.f`).
  * Updated test runner `scripts/run_uvm.sh` to support VCS, Xcelium, and Questa.
  * Added convenience targets in `Makefile` (`lint`, `sim-rtl`, `docs`).
- **Continuous integration**: Maintained `.github/workflows/ci.yml` for linting and link verification.

---

## v6.0 — Adaptive Margin (`ADAPT_MARGIN`)

- **Adaptive bias**: Added optional `ADAPT_MARGIN` parameter in `route_select.v`.
- When `ADAPT_MARGIN = m > 0`, adaptive mode retains the deterministic port unless an alternative candidate has at least `m` fewer flits.
- Configurable via top-level `ADAPT_MARGIN` parameter in `noc_top.v`.

---

## v5.0 — Column Balancing Route (`oe_x21`) and Source Column Turn Rule

- **Column balancing**: Added `route_compute.oe_x21` (`DET_VARIANT = 2`). Balances vertical link load between columns 1 and 2 for complement traffic.
- **Turn exception**: Added `x == src_x` exception in Odd–Even candidate logic. Allows eastbound packets to turn vertically at the source column.

---

## v4.0 — Unified Verification Environment

- Consolidated block-level testbenches into the top-level UVM environment.
- Implemented cycle-exact reference model (`hy_model.svh`) and concurrent SVA checkers.

---

## v3.0 — Source-Parity Deterministic Route (`oe_par`)

- **Parity routing**: Added `route_compute.oe_par` (`DET_VARIANT = 1`). Packets from even-parity sources (`src_x ⊕ src_y == 0`) choose vertical routing first when allowed.
- Distributes deterministic traffic across both dimensions within legal Odd–Even turns.

---

## v2.0 — No-Drain Direct Mode Switching

- **Direct mode switch**: Added `mode_switch_direct.v` for `SWITCH_POLICY = 1`.
- Enables switching between deterministic Odd–Even (`oe_fixed`) and adaptive Odd–Even with traffic in flight.
- Removes drain delays, injection stalls, and handshake requirements.

---

## v1.0 — Baseline Drain-and-Switch Architecture

- **Initial release**: Implemented 4×4 mesh wormhole NoC with EWMA congestion filtering and dual-threshold hysteresis.
- Global FSM (`transition_controller.v`) executes safe drain-and-switch mode changes between XY and adaptive Odd–Even routing.
