# Benchmarks — HYSTERoC v6

All benchmark scripts, raw data, logs, traces, and figures in this repository are strictly **`v6`** (`SWITCH_POLICY = 1`, `DET_VARIANT = 2` (`oe_x21`), `ADAPT_MARGIN = 2`, `DUAL = 1`, `USE_EWMA = 1`, `THIGH = 160`, `TLOW = 96`).

| Folder / Report | Contents | Summary Doc |
|---|---|---|
| [`noxim/`](noxim/README.md) | `noxim_v6.patch` for `davidepatti/noxim`, RTL-matched traffic tables (`transpose_nodiag.txt`, `complement.txt`), Verilator wrapper (`rtl_harness/`), sweep/plot scripts, `840` same-sim Noxim runs + `560` cross-sim Verilator vs. Noxim runs, and 7 PNG plots | [docs/noxim_benchmark.md](../docs/noxim_benchmark.md) |
| [`noxim/bursty/`](noxim/bursty/) | **864** constant-mean 2-state Markov-modulated (ON/OFF) bursty Noxim `v6` runs (`L_ON = 1, 2, 5, 10` pkts, `ρ = 0.10/0.30/0.50`, 3 seeds), `bursty_raw.csv`, `bursty_summary.json`, scripts, and 3 PNG plots | [NOXIM_BURSTY_TRAFFIC_REPORT.md](NOXIM_BURSTY_TRAFFIC_REPORT.md) |
| [`v6_multiseed/`](v6_multiseed/README.md) | **63** executed multi-seed low/mid/high load Verilator `v6` RTL runs (`5` seeds on `uniform`/`transpose`/`hotspot`, `3` seeds on `complement`/`neighbour`, loads `0.10/0.30/0.60`), all 63 `.log` files, `results.csv`, `summary.json`, and cycle-by-cycle hysteresis traces + plot (`traces/`) | [docs/experiments.md](../docs/experiments.md) §7.6 |

For automated UVM multi-seed execution on Xcelium, VCS, or Questa, use [`scripts/run_v6_multiseed.sh`](../scripts/run_v6_multiseed.sh).
