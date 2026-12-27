# HYSTERoC v6 — UVM Regression Report (Cadence Xcelium 25.03)

Detailed log report of the **18 / 18 passing** `v6` UVM 1.2 regression executed on **27 Dec 2026** in **Cadence Xcelium 25.03** (`https://edaplayground.com/x/vPyK`).

---

## 1. Environment & Configuration

| Setting | Value |
|---|---|
| Simulator | Cadence Xcelium 25.03 |
| Library | UVM 1.2 (`SystemVerilog/Verilog`) |
| Compile Options | `-timescale 1ns/1ns -sysv` |
| Run Options | `-access +rw +UVM_TESTNAME=<test>` |
| Seed | Simulator default (1 seed per test; multi-seed automation in [`scripts/run_v6_multiseed.sh`](../scripts/run_v6_multiseed.sh)) |
| Verified `test.sv` DUT bindings | `.SWITCH_POLICY(SWITCH_POLICY)`, `.DET_VARIANT(DET_VARIANT)`, `.ADAPT_MARGIN(ADAPT_MARGIN)` explicitly connected on `noc_top dut` |
| Common `[TEST]` banner | `cfg: policy=1 det=2 xy_only=0 dual=1 ewma=1 thigh=160 tlow=96 wd=1000 \| chk sb=1 route=1 prot=1 lat=1 \| expect_timeout=0` |
| Active SVA branch | `hy_sva #(.SWITCH_POLICY(1))` → `g_nodrain` |

> **Summary:** **18 / 18 applicable tests PASSED** (`0` `UVM_WARNING`, `0` `UVM_ERROR`, `0` `UVM_FATAL`, `0` scoreboard errors, `0` protocol errors, `0` SVA failures, `0` hop-monitor errors, `0` pending packets, `0` min-latency excess over `distance + length`). `hy_watchdog_test` is skipped because it applies only to `SWITCH_POLICY = 0` (drain-and-switch).

---

## 2. Full Test Log Summary

| # | Test | Result | `INFO / WARN / ERR / FATAL` | `[SB]` Packets (Flits) Inj → Del | Pending / Err / MinExc | `[PROT]` Cycles | Mode Changes (in-flight) | `[HOP_MON]` Hops (Flits) | Sim Time | Wall |
|---:|---|---|---:|---|---:|---:|---:|---|---:|---:|
| 1 | `hy_smoke_test` | PASS | `62 / 0 / 0 / 0` | `1 (4)` → `1 (4)` | `0 / 0 / 0` | 42 | 0 (0) | `7 (28)` | `495 ns` | `9s` |
| 2 | `hy_zero_load_test` | PASS | `63 / 0 / 0 / 0` | `4 (16)` → `4 (16)` | `0 / 0 / 0` | 93 | 0 (0) | `17 (68)` | `1,005 ns` | `10s` |
| 3 | `hy_all_pairs_test` | PASS | `62 / 0 / 0 / 0` | `480 (1,920)` → `480 (1,920)` | `0 / 0 / 0` | 322 | 2 (2) | `1,760 (7,040)` | `3,295 ns` | `9s` |
| 4 | `hy_flow_test` | PASS | `62 / 0 / 0 / 0` | `200 (800)` → `200 (800)` | `0 / 0 / 0` | 1,037 | 0 (0) | `1,400 (5,600)` | `10,445 ns` | `10s` |
| 5 | `hy_uniform_test` | PASS | `63 / 0 / 0 / 0` | `1,985 (7,940)` → `1,985 (7,940)` | `0 / 0 / 0` | 5,088 | 2 (2) | `7,248 (28,992)` | `50,955 ns` | `11s` |
| 6 | `hy_hotspot_test` | PASS | `63 / 0 / 0 / 0` | `2,009 (8,036)` → `2,009 (8,036)` | `0 / 0 / 0` | 5,093 | 90 (87) | `6,929 (27,716)` | `51,005 ns` | `11s` |
| 7 | `hy_transpose_test` | PASS | `63 / 0 / 0 / 0` | `1,550 (6,200)` → `1,550 (6,200)` | `0 / 0 / 0` | 5,097 | 0 (0) | `6,766 (27,064)` | `51,045 ns` | `11s` |
| 8 | `hy_phased_test` | PASS | `67 / 0 / 0 / 0` | `7,253 (29,012)` → `7,253 (29,012)` | `0 / 0 / 0` | 9,191 | 58 (58) | `26,676 (106,704)` | `91,985 ns` | `14s` |
| 9 | `hy_oscillate_test` | PASS | `86 / 0 / 0 / 0` | `5,508 (22,032)` → `5,508 (22,032)` | `0 / 0 / 0` | 7,384 | 30 (23) | `20,178 (80,712)` | `73,915 ns` | `12s` |
| 10 | `hy_nodrain_test` | PASS | `86 / 0 / 0 / 0` | `5,508 (22,032)` → `5,508 (22,032)` | `0 / 0 / 0` | 7,384 | 30 (23) | `20,178 (80,712)` | `73,915 ns` | `14s` |
| 11 | `hy_compare_test` | PASS | `84 / 0 / 0 / 0` | `37,853 (151,412)` → `37,853 (151,412)` | `0 / 0 / 0` | 42,599 | 564 (564) | `138,752 (555,008)` | `426,065 ns` | `30s` |
| 12 | `hy_patterns_all_test` | PASS | `68 / 0 / 0 / 0` | `7,615 (30,460)` → `7,615 (30,460)` | `0 / 0 / 0` | 9,055 | 134 (134) | `29,326 (117,304)` | `90,625 ns` | `14s` |
| 13 | `hy_lengths_test` | PASS | `63 / 0 / 0 / 0` | `1,084 (9,852)` → `1,084 (9,852)` | `0 / 0 / 0` | 6,241 | 102 (94) | `4,069 (37,019)` | `62,485 ns` | `12s` |
| 14 | `hy_loopback_test` | PASS | `62 / 0 / 0 / 0` | `64 (256)` → `64 (256)` | `0 / 0 / 0` | 64 | 0 (0) | `64 (256)` | `715 ns` | `10s` |
| 15 | `hy_bubble_test` | PASS | `63 / 0 / 0 / 0` | `2,320 (9,280)` → `2,320 (9,280)` | `0 / 0 / 0` | 5,084 | 160 (160) | `8,485 (33,940)` | `50,915 ns` | `13s` |
| 16 | `hy_backpressure_test` | PASS | `62 / 0 / 0 / 0` | `3,273 (13,092)` → `3,273 (13,092)` | `0 / 0 / 0` | 8,179 | 58 (58) | `11,952 (47,808)` | `81,865 ns` | `12s` |
| 17 | `hy_reset_test` | PASS | `62 / 0 / 0 / 0` | `4,341 (17,364)` → `4,332 (17,328)` | `0 / 0 / 0` | 7,077 | 46 (46) | `15,860 (63,397)` | `70,965 ns` | `13s` |
| 18 | `hy_regress_test` | PASS | `95 / 0 / 0 / 0` | `21,127 (90,110)` → `21,127 (90,110)` | `0 / 0 / 0` | 39,151 | 444 (434) | `78,708 (335,433)` | `391,585 ns` | `23s` |
| — | `hy_watchdog_test` | Skipped | — | — | — | — | — | — | — | — |

Notes:
- Every passing test printed `*** HYSTERoC TEST PASSED ***`, `0 cycles in ERROR, 0 errors, 0 SVA failures` (`[PROT]`), and `0 errors` (`[HOP_MON]`).
- `hy_reset_test`: 9 in-flight packets (36 flits) were flushed cleanly by the intentional mid-run reset (`pending 0, errors 0`).
- `hy_zero_load_test`: `[TEST] 4 zero-load flows checked`.
- `hy_nodrain_test` extends `hy_oscillate_test`, producing identical stimulus (`5,508` packets, `30` mode changes, `23` with flits in flight).
- `hy_watchdog_test` only applies under `SWITCH_POLICY = 0` (drain-and-switch).

---

## 3. Workload Details Logged

- `hy_uniform_test`: 1 phase — `HY_PAT_UNIFORM`, `0.100` flits/node/cycle, `5,000` cycles.
- `hy_hotspot_test`: 1 phase — `HY_PAT_HOTSPOT`, `0.100` flits/node/cycle, `5,000` cycles.
- `hy_transpose_test`: 1 phase — `HY_PAT_TRANSPOSE`, `0.100` flits/node/cycle, `5,000` cycles.
- `hy_phased_test`: 5 phases — `HY_PAT_UNIFORM`: `0.040` (`1,500` c) → `0.195` (`1,500` c) → `0.350` (`3,000` c) → `0.195` (`1,500` c) → `0.040` (`1,500` c).
- `hy_oscillate_test` / `hy_nodrain_test`: 24 phases — alternating `HY_PAT_UNIFORM` `0.400` / `0.040` flits/node/cycle, `300` cycles each.
- `hy_patterns_all_test`: 6 phases — `UNIFORM`, `HOTSPOT`, `TRANSPOSE`, `COMPLEMENT`, `NEIGHBOUR`, `BITREV` at `0.250` flits/node/cycle, `1,500` cycles each.
- `hy_lengths_test`: 1 phase — `HY_PAT_UNIFORM`, `0.100` flits/node/cycle, `6,000` cycles (hits `len.l2`, `len.l3`, `len.longer`).
- `hy_bubble_test`: 1 phase — `HY_PAT_UNIFORM`, `0.120` flits/node/cycle, `5,000` cycles (hits `bubble.on`, `sink.random_`, `nstall.*`).
- `hy_regress_test`: 33 phases combined (uniform `5,000` c @ `0.100`, 24-phase oscillate `0.400/0.040` @ `300` c, 6-pattern sweep @ `0.250/1,500` c, variable lengths `6,000` c @ `0.100`, bubble `3,000` c @ `0.120`).

---

## 4. `hy_compare_test` Per-Level Log (`v6`, `HY_PAT_UNIFORM`)

`[CMP_SUM] dual=1 xy_only=0 ewma=1 thigh=160 tlow=96 thresh_single=128 | pattern=HY_PAT_UNIFORM ramp 100..350 step 25 dwell 2000 | packets=37646 mean_latency=8.09 accepted=0.224 | MODE_CHANGES=564 in 42000 cycles (13 per 1000 cycles)`

| Level | Offered Load (f/n/c) | Packets | Mean Latency (cyc) | Accepted (f/n/c) | Mode Changes |
|---:|---:|---:|---:|---:|---:|
| 0 | 0.100 | 778 | 6.94 | 0.097 | 2 |
| 1 | 0.125 | 1,040 | 7.16 | 0.130 | 4 |
| 2 | 0.150 | 1,271 | 7.36 | 0.158 | 26 |
| 3 | 0.175 | 1,421 | 7.51 | 0.177 | 22 |
| 4 | 0.200 | 1,636 | 7.85 | 0.204 | 40 |
| 5 | 0.225 | 1,879 | 7.78 | 0.234 | 40 |
| 6 | 0.250 | 1,987 | 7.89 | 0.248 | 49 |
| 7 | 0.275 | 2,273 | 8.28 | 0.284 | 44 |
| 8 | 0.300 | 2,439 | 8.66 | 0.304 | 27 |
| 9 | 0.325 | 2,658 | 8.73 | 0.332 | 17 |
| 10 | 0.350 | 2,896 | 9.29 | 0.362 | 2 |
| 11 | 0.325 | 2,701 | 8.75 | 0.337 | 16 |
| 12 | 0.300 | 2,443 | 8.31 | 0.305 | 38 |
| 13 | 0.275 | 2,301 | 8.31 | 0.287 | 52 |
| 14 | 0.250 | 1,982 | 8.00 | 0.247 | 53 |
| 15 | 0.225 | 1,874 | 7.76 | 0.234 | 44 |
| 16 | 0.200 | 1,589 | 7.66 | 0.198 | 31 |
| 17 | 0.175 | 1,431 | 7.52 | 0.178 | 29 |
| 18 | 0.150 | 1,251 | 7.42 | 0.156 | 20 |
| 19 | 0.125 | 957 | 7.08 | 0.119 | 0 |
| 20 | 0.100 | 839 | 7.17 | 0.104 | 8 |

---

## 5. Functional Coverage Closure (Xcelium 25.03 `-coverage functional`)

Re-ran `hy_regress_test` with `-coverage functional` (compile) and `-covoverwrite` (run), **completely eliminating `*N,COVNSM`** (`0` warnings, `0` errors, `0` fatals, `0` SVA failures, `31s` wall time, database saved to `./cov_work/scope/test/icc_00000000_686435cc.ucd`):

| Covergroup | Coverage | Detail (`[COV_DETAIL]`) |
|---|---:|---|
| **`pkt`** | **100.0%** | `src 100 · dst 100 · x_src_dst 100 · dist 100 · len 100 · x_dist_mode 100` |
| **`hop`** | **100.0%** | `router 100 · port 100 · x_port_mode 100 · x_router_port 100 · x_choice 100` |
| **`cfg`** | **100.0%** | All `v6` configuration bins hit |
| **`dir`** | **100.0%** | All direction bins hit |
| **`net`** | **87.8%** | `full 100 · busy 100 · stall 100 · x_full_mode 90 · x_busy_mode 100 · x_stall_mode 100 · x_state_stall 50` *(drain FSM states N/A)* |
| **`ctrl`** | **70.6%** | `state 14 · step 0 · mode 100 · req 100 · cong 100 · x_cong_mode 80 · x_req_mode 100` *(only `RUN` state active in no-drain)* |

### `[COV_HOLES]` Built-in Bin Tracker (78 bins total)

| Test | Unhit Bins (of 78) | Hit / 78 | Applicable (`SWITCH_POLICY = 1`, of 71) | Key Unhit Bins |
|---|---:|---:|---:|---|
| `hy_regress_test` | 10 | 68 (87.2%) | **68 / 71 (95.8%)** | 7 drain `step.*` (N/A) + `xcong.saturated_xy`, `xfull.many_xy`, `xcong.zero_adapt` |
| `hy_backpressure_test` | 17 | 61 (78.2%) | 61 / 71 (85.9%) | 7 `step.*` + `len.*`, `dist.d0`, `bubble.on`, `xcong.*`, `xfull.many_xy`, `xdist.d0_*` |
| `hy_lengths_test` | 25 | 53 (67.9%) | 53 / 71 (74.6%) | Hits `len.l2`, `len.l3`, `len.longer`; misses `step.*`, `cong.saturated`, `dist.d0`, `sink.*`, `bubble.on`, `nfull.many`, `nstall.*` |
| `hy_bubble_test` | 27 | 51 (65.4%) | 51 / 71 (71.8%) | Hits `bubble.on`, `sink.random_`, `nstall.*` |
| `hy_reset_test` | 30 | 48 (61.5%) | 48 / 71 (67.6%) | — |
| `hy_loopback_test` | 63 | 15 (19.2%) | 15 / 71 (21.1%) | Hits `dist.d0`, `xdist.d0_xy` |

*(The 7 `step.*` bins — `run_to_quiesce`, `quiesce_to_wait`, `wait_to_drain`, `drain_to_switch`, `switch_to_resume`, `resume_to_run`, `to_error` — belong exclusively to the legacy `SWITCH_POLICY = 0` drain-and-switch FSM; `xcong.saturated_xy`, `xfull.many_xy`, and `xcong.zero_adapt` are intentionally avoided by hysteresis switching out of XY before saturation and out of adaptive at zero congestion.)*

---

## 6. Reproducing & Multi-Seed Automation

- **Single test:** `./scripts/run_uvm.sh --sim xrun --test hy_regress_test` *(defaults to `v6`: `POLICY=1`, `DET=2`, `MARGIN=2`)*
- **Multi-seed + low/mid/high loads (`3` seeds standard, `5` seeds × `100/300/600` on uniform/transpose/hotspot, saves raw `.log` files + `summary.csv`):**
  ```bash
  ./scripts/run_v6_multiseed.sh --sim xrun    # or vcs | questa | verilator
  ```
- **EDA Playground multi-seed example:**
  `-access +rw +UVM_TESTNAME=hy_uniform_test +HY_LOAD=600 -svseed 3`
- **Multi-seed Verilator `v6` RTL sweep (already executed, 63 raw logs):** [`benchmarks/v6_multiseed/`](../benchmarks/v6_multiseed/README.md)
