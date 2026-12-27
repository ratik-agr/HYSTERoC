#!/usr/bin/env bash
# =============================================================================
# benchmarks/v6_multiseed/run_verilator_multiseed.sh
# Compiles HYSTERoC v6 (SWITCH_POLICY=1, DET_VARIANT=2, ADAPT_MARGIN=2) for
# seeds 1..5 using Verilator and executes 63 multi-seed + low/mid/high runs:
#   - 5 seeds (1..5) for uniform, transpose, hotspot
#   - 3 seeds (1..3) for complement, neighbour
#   - Loads: 0.10 (low), 0.30 (mid), 0.60 (high) flits/node/cycle
# Stores individual run logs under benchmarks/v6_multiseed/logs/ and writes
# results.csv + summary.json.
# =============================================================================
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
BUILD_DIR="${VERILATOR_BUILD_DIR:-/tmp/hy_v6_multiseed_build}"
LOG_DIR="$SCRIPT_DIR/logs"
mkdir -p "$BUILD_DIR" "$LOG_DIR"

VERILATOR_BIN="${VERILATOR_BIN:-verilator}"
HY_SRCS="$REPO_ROOT/rtl/router/input_fifo.v $REPO_ROOT/rtl/control/ewma_filter.v $REPO_ROOT/rtl/control/congestion_estimator.v $REPO_ROOT/rtl/control/hysteresis_controller.v $REPO_ROOT/rtl/router/round_robin_arbiter.v $REPO_ROOT/rtl/router/route_compute.v $REPO_ROOT/rtl/router/route_select.v $REPO_ROOT/rtl/router/packet_tracker.v $REPO_ROOT/rtl/router/switch_allocator.v $REPO_ROOT/rtl/router/crossbar.v $REPO_ROOT/rtl/router/noc_router.v $REPO_ROOT/rtl/control/drain_detector.v $REPO_ROOT/rtl/control/transition_controller.v $REPO_ROOT/rtl/control/mode_switch_direct.v $REPO_ROOT/rtl/top/noc_top.v $REPO_ROOT/rtl/bench/performance_monitor.v $REPO_ROOT/rtl/bench/traffic_generator.v $REPO_ROOT/rtl/bench/packet_sink.v $REPO_ROOT/benchmarks/noxim/rtl_harness/hy_wrap.v"
SIM_MAIN="$REPO_ROOT/benchmarks/noxim/rtl_harness/sim_main.cpp"

FLAGS="--cc --exe -O3 -Wno-fatal -Wno-WIDTH -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM -Wno-UNOPTFLAT -Wno-BLKSEQ -Wno-LATCH -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD -I$REPO_ROOT/rtl/common --top-module hy_wrap"

for s in 1 2 3 4 5; do
  mkdir -p "$BUILD_DIR/s$s"
  if [ ! -x "$BUILD_DIR/s$s/Vhy_wrap" ]; then
    echo "=== Building Verilator v6 binary (SEED=$s) ==="
    "$VERILATOR_BIN" $FLAGS -GXY_ONLY=0 -GDUAL=1 -GUSE_EWMA=1 -GTHIGH=160 -GTLOW=96 \
      -GSWITCH_POLICY=1 -GDET_VARIANT=2 -GADAPT_MARGIN=2 -GSEED=$s \
      --Mdir "$BUILD_DIR/s$s" $HY_SRCS "$SIM_MAIN" >/dev/null
    make -C "$BUILD_DIR/s$s" -f Vhy_wrap.mk -j4 Vhy_wrap >/dev/null
  fi
done

BUILD_DIR="$BUILD_DIR" LOG_DIR="$LOG_DIR" OUT_DIR="$SCRIPT_DIR" python3 - <<'PY'
import csv, json, os, subprocess
from concurrent.futures import ThreadPoolExecutor, as_completed
from statistics import mean, stdev

build_dir = os.environ["BUILD_DIR"]
log_dir = os.environ["LOG_DIR"]
out_dir = os.environ["OUT_DIR"]

WARMUP = 2000
MEASURE = 20000
LOADS = [0.10, 0.30, 0.60]
PATTERNS = [
    ("uniform",    0, [1, 2, 3, 4, 5]),
    ("transpose",  2, [1, 2, 3, 4, 5]),
    ("hotspot",    1, [1, 2, 3, 4, 5]),
    ("complement", 3, [1, 2, 3]),
    ("neighbour",  4, [1, 2, 3]),
]

def run_job(pat_name, pat_id, load, seed):
    rate = round(load * 65536.0 / 4.0)
    offered = 4.0 * rate / 65536.0
    bin_path = os.path.join(build_dir, f"s{seed}", "Vhy_wrap")
    cmd = [bin_path, "--rate", str(rate), "--pat", str(pat_id),
           "--hotnode", "5", "--hotpct", "64",
           "--warmup", str(WARMUP), "--measure", str(MEASURE)]
    out = subprocess.check_output(cmd, text=True).strip()
    d = json.loads(out)
    log_path = os.path.join(log_dir, f"{pat_name}_l{int(round(load*100)):02d}_s{seed}.log")
    with open(log_path, "w") as lf:
        lf.write(f"CMD: ./build/ms/s{seed}/Vhy_wrap --rate {rate} --pat {pat_id} --hotnode 5 --hotpct 64 --warmup {WARMUP} --measure {MEASURE}\n")
        lf.write(f"CFG: v6 SWITCH_POLICY=1 DET_VARIANT=2 ADAPT_MARGIN=2 DUAL=1 USE_EWMA=1 THIGH=160 TLOW=96 SEED={seed}\n")
        lf.write(f"PAT: {pat_name} (id={pat_id}) offered_load={offered:.5f} f/n/c warmup={WARMUP} measure={MEASURE}\n")
        lf.write(f"RESULT: {out}\n")
        errs = d["bad"] + d["proto_err"] + d["alloc_err"] + d["drain_to"]
        lf.write(f"STATUS: {'PASS' if errs == 0 else 'FAIL'} (errors={errs})\n")
    return {
        "pattern": pat_name, "load": load, "offered_fpc": round(offered, 5), "seed": seed,
        "pkts": d["pkts"], "thr_ip": d["thr_ip"],
        "avg_lat_tot": d["avg_lat_tot"], "avg_lat_net": d["avg_lat_net"], "max_lat_tot": d["max_lat_tot"],
        "switches": d["switches"], "pp50": d["pp50"], "pp100": d["pp100"],
        "adapt_frac": round(d["adapt_cyc"] / MEASURE, 4),
        "dropped": d["dropped"],
        "errors": d["bad"] + d["proto_err"] + d["alloc_err"] + d["drain_to"],
        "stall_max": d["stall_max"],
    }

rows = []
with ThreadPoolExecutor(max_workers=10) as ex:
    futs = [ex.submit(run_job, pn, pid, ld, s)
            for pn, pid, seeds in PATTERNS for ld in LOADS for s in seeds]
    for f in as_completed(futs):
        rows.append(f.result())

rows.sort(key=lambda r: (r["pattern"], r["load"], r["seed"]))
with open(os.path.join(out_dir, "results.csv"), "w", newline="") as f:
    w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
    w.writeheader()
    w.writerows(rows)

grp = {}
for r in rows:
    grp.setdefault((r["pattern"], r["load"]), []).append(r)

summary = []
for (pat, ld), items in sorted(grp.items()):
    summary.append({
        "pattern": pat, "load": ld, "n_seeds": len(items),
        "thr_ip_mean": round(mean(x["thr_ip"] for x in items), 5),
        "thr_ip_sd": round(stdev(x["thr_ip"] for x in items), 5),
        "avg_lat_mean": round(mean(x["avg_lat_tot"] for x in items), 3),
        "avg_lat_sd": round(stdev(x["avg_lat_tot"] for x in items), 3),
        "switches_mean": round(mean(x["switches"] for x in items), 2),
        "switches_sd": round(stdev(x["switches"] for x in items), 2),
        "pp50_mean": round(mean(x["pp50"] for x in items), 2),
        "adapt_frac_mean": round(mean(x["adapt_frac"] for x in items), 4),
        "dropped_max": max(x["dropped"] for x in items),
        "errors_sum": sum(x["errors"] for x in items),
    })

with open(os.path.join(out_dir, "summary.json"), "w") as f:
    json.dump(summary, f, indent=2)

tot_err = sum(r["errors"] for r in rows)
print(f"Completed {len(rows)} Verilator v6 runs ({len(summary)} points), total errors={tot_err}")
for item in summary:
    print(f"{item['pattern']:<11} load={item['load']:.2f} n={item['n_seeds']} "
          f"thr={item['thr_ip_mean']:.4f}±{item['thr_ip_sd']:.4f} "
          f"lat={item['avg_lat_mean']:>6.1f}±{item['avg_lat_sd']:>5.1f} "
          f"sw={item['switches_mean']:>6.1f}±{item['switches_sd']:>4.1f} "
          f"drop_max={item['dropped_max']} err={item['errors_sum']}")
PY
