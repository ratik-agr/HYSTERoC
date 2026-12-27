# HYSTERoC v6 — Noxim & Verilator Benchmark Suite

This directory contains the reproducible **v6-matched** Noxim benchmark suite and the cross-simulator Verilator RTL vs. Noxim comparison. Every `HYSTEROC_V6` parameter and protocol rule mirrors `rtl/` (`noc_top.v` v6 no-drain baseline):

| Parameter / Rule | Value | RTL Source |
|---|---|---|
| Mesh / packets / buffer / VCs | 4×4, 4-flit packets, depth 4, 1 VC | `rtl/common/hysteroc.vh` |
| Controller scope | Global max of 16 routers' EWMA (`α = 1/8`) | `rtl/top/noc_top.v` |
| Hysteresis thresholds | `THIGH = 160`, `TLOW = 96` (occ `0..4 → 0,64,128,192,255`) | `rtl/control/hysteresis_controller.v` |
| Switching policy | No-drain (`SWITCH_POLICY = 1`, 1-cycle update) | `rtl/control/mode_switch_direct.v` |
| Deterministic route | `oe_x21` (`DET_VARIANT = 2`, includes `x == src_x` turn rule) | `rtl/router/route_compute.v` |
| Adaptive margin & tie-break | `ADAPT_MARGIN = 2`, deterministic `E → S → W → N` | `rtl/router/route_select.v` |

> **Critical link-rate note:** Noxim's alternating-bit handshake (`req`/`ack` on `clock.pos()`) caps single-link bandwidth at **0.50 flits/cycle**, whereas HYSTERoC RTL's registered `valid`/`ready` link transfers **1.00 flit/cycle**. Use the same-simulator Noxim suite (`run_noxim_only.py`) for pure algorithm comparisons, and normalized load (`ρ = offered / link_bw`) for cross-simulator comparisons (`run_bench.py`).

## Layout

- `noxim_v6.patch` — Unified patch for `davidepatti/noxim` (`src/Router.cpp`, `src/Main.cpp`, `bin/power.yaml`) adding `HYSTEROC_V6`, `HYSTEROC_BASE`, `HYSTEROC_EWMA1T`, `HYSTEROC_RAW1T`, and mode-switch instrumentation for `DYAD`.
- `traffic/` — Noxim traffic tables matched to HYSTERoC RTL patterns (`transpose_nodiag.txt` = `pat=2` without diagonal self-traffic, `complement.txt` = `pat=3`).
- `rtl_harness/` — Verilator wrapper (`hy_wrap.v`, `sim_main.cpp`) driving `rtl/` (`noc_top`, `traffic_generator`, `packet_sink`, `performance_monitor`).
- `scripts/` — Sweep runners and plot/table generators (`run_noxim_only.py`, `run_bench.py`, `analyze_noxim_only.py`, `analyze.py`, `make_plots.py`).
- `results/` — Raw CSVs and aggregated JSON summaries (`840` same-sim Noxim runs + `560` cross-sim runs).
- `plots/` — Generated PNG figures embedded in [docs/noxim_benchmark.md](../../docs/noxim_benchmark.md).
- `bursty/` — Constant-mean 2-state Markov-modulated (ON/OFF) bursty sweep (`864` runs, `L_ON = 1, 2, 5, 10` pkts, `ρ = 0.10/0.30/0.50`, 3 seeds), scripts, CSV/JSON results, and 3 PNG plots. See [NOXIM_BURSTY_TRAFFIC_REPORT.md](../NOXIM_BURSTY_TRAFFIC_REPORT.md).

## Reproducing

### 1. Build patched Noxim

Requires `g++`, `make`, SystemC (`libsystemc-dev`), and `yaml-cpp` (`libyaml-cpp-dev`).

```bash
git clone --depth 1 https://github.com/davidepatti/noxim.git benchmarks/noxim/noxim
cd benchmarks/noxim/noxim
patch -p1 < ../noxim_v6.patch
make -C bin -j$(nproc) OTHER="-Wall -DSC_NO_WRITE_CHECK -std=c++17" \
  INCDIR="-I../src" LIBDIR="-L../src"
```

### 2. Run the same-simulator 4×4 Noxim sweep (840 runs, 3 seeds)

```bash
NOXIM_DIR=benchmarks/noxim/noxim python3 benchmarks/noxim/scripts/run_noxim_only.py
python3 benchmarks/noxim/scripts/analyze_noxim_only.py
```

### 3. Run the cross-simulator Verilator vs. Noxim sweep (560 runs)

Compile the 5 Verilator models from repo root (using `benchmarks/noxim/rtl_harness/hy_wrap.v` and `sim_main.cpp`), then run:

```bash
VERILATOR_DIR=benchmarks/noxim/build NOXIM_DIR=benchmarks/noxim/noxim \
  python3 benchmarks/noxim/scripts/run_bench.py
python3 benchmarks/noxim/scripts/analyze.py
python3 benchmarks/noxim/scripts/make_plots.py
```

### 4. Run the bursty Markov-modulated Noxim sweep (864 runs, 3 seeds)

```bash
NOXIM_BIN=benchmarks/noxim/noxim/bin/noxim \
NOXIM_CFG=benchmarks/noxim/noxim/config_examples/default_configMeshNoHUB.yaml \
NOXIM_PWR=benchmarks/noxim/noxim/bin/power.yaml \
  python3 benchmarks/noxim/bursty/scripts/run_bursty_noxim.py
python3 benchmarks/noxim/bursty/scripts/analyze_bursty_noxim.py
```

Note: `run_bursty_noxim.py` writes explicit 4-column `src dst R Q` traffic tables for `transpose` and `complement` because Noxim's `GlobalTrafficTable::load()` otherwise ignores global `-pir R custom Q` and defaults `por = pir`.

See [docs/noxim_benchmark.md](../../docs/noxim_benchmark.md) and [NOXIM_BURSTY_TRAFFIC_REPORT.md](../NOXIM_BURSTY_TRAFFIC_REPORT.md) for the full analysis, tables, plots, and caveats.
