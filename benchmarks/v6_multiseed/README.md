# HYSTERoC v6 — Multi-Seed & Low/Mid/High Load Sweeps

This folder holds the **actual multi-seed Verilator `v6` RTL sweep** (`63` runs, `0` errors), individual run logs, and aggregated statistics. All runs use strict `v6` parameters:

`SWITCH_POLICY = 1`, `DET_VARIANT = 2` (`oe_x21`), `ADAPT_MARGIN = 2`, `DUAL = 1`, `USE_EWMA = 1`, `THIGH = 160`, `TLOW = 96`, `2,000` warmup + `20,000` measured cycles.

## Matrix

| Pattern | Seeds | Offered Loads (flits/node/cycle) | Total Runs |
|---|---:|---|---:|
| `uniform` | **5** (`1..5`) | `0.10` (low), `0.30` (mid), `0.60` (high) | 15 |
| `transpose` | **5** (`1..5`) | `0.10` (low), `0.30` (mid), `0.60` (high) | 15 |
| `hotspot` *(node 5, 25%)* | **5** (`1..5`) | `0.10` (low), `0.30` (mid), `0.60` (high) | 15 |
| `complement` | **3** (`1..3`) | `0.10` (low), `0.30` (mid), `0.60` (high) | 9 |
| `neighbour` | **3** (`1..3`) | `0.10` (low), `0.30` (mid), `0.60` (high) | 9 |
| **Total** | | | **63** |

## Files

- `run_verilator_multiseed.sh` — compiles `SEED = 1..5` Verilator binaries and executes all `63` runs in parallel, saving logs and summaries.
- `logs/<pattern>_l<load>_s<seed>.log` — individual command, config, JSON metrics, and `PASS/FAIL` status for every run.
- `results.csv` — all `63` raw rows.
- `summary.json` — mean ± SD across seeds for throughput, latency, switches, ping-pong (`≤50` cyc), adaptive fraction, drops, and errors.
- `traces/` — cycle-by-cycle `v6` congestion/mode-switch CSVs (`uniform_l30_trace.csv`, `transpose_l30_trace.csv`), Verilator trace harness (`hy_trace_wrap.v`, `trace_main.cpp`), and `fig_hysteresis_trace.png`.

## Reproducing

### Verilator RTL multi-seed sweep
```bash
bash benchmarks/v6_multiseed/run_verilator_multiseed.sh
# or via the unified wrapper:
./scripts/run_v6_multiseed.sh --sim verilator
```

### UVM multi-seed & low/mid/high load sweep (Xcelium / VCS / Questa)
Run the automated bash script on a machine with a commercial UVM simulator (compiles once, runs **3 seeds** on all 15 standard applicable UVM tests, and **5 seeds × loads `100, 300, 600`** on `hy_uniform_test`, `hy_transpose_test`, and `hy_hotspot_test`, saving all logs + `summary.csv` to `sim/logs/v6_multiseed/`):

```bash
./scripts/run_v6_multiseed.sh --sim xrun     # Cadence Xcelium
./scripts/run_v6_multiseed.sh --sim vcs      # Synopsys VCS
./scripts/run_v6_multiseed.sh --sim questa   # Siemens Questa
```

On EDA Playground (Xcelium), pass `-svseed <1..5>` and `+HY_LOAD=<100|300|600>` in Run Options, e.g.:
```text
-access +rw +UVM_TESTNAME=hy_uniform_test +HY_LOAD=600 -svseed 3
```
