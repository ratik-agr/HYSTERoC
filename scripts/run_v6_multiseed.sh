#!/usr/bin/env bash
# =============================================================================
# scripts/run_v6_multiseed.sh : Automated v6 multi-seed & high-load runner
#
# Runs:
#   - 3 seeds (1..3) for all 15 standard applicable UVM tests
#   - 5 seeds (1..5) for key pattern tests (uniform, transpose, hotspot)
#     across low, mid, and high offered loads (100, 300, 600 per-mille)
#   - Saves every raw simulator log under sim/logs/v6_multiseed/
#   - Writes aggregated CSV summary to sim/logs/v6_multiseed/summary.csv
#
# Usage:
#   ./scripts/run_v6_multiseed.sh --sim xrun      # Cadence Xcelium
#   ./scripts/run_v6_multiseed.sh --sim vcs       # Synopsys VCS
#   ./scripts/run_v6_multiseed.sh --sim questa    # Siemens Questa
#   ./scripts/run_v6_multiseed.sh --sim verilator # Local Verilator v6 RTL sweep
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."

SIM="xrun"
LOG_DIR="sim/logs/v6_multiseed"
STD_SEEDS="1 2 3"
KEY_SEEDS="1 2 3 4 5"
HIGH_LOADS="100 300 600"
CYCLES="5000"
TIMEOUT="3000000"

while [ $# -gt 0 ]; do
  case "$1" in
    --sim)      SIM="$2"; shift 2;;
    --log-dir)  LOG_DIR="$2"; shift 2;;
    --cycles)   CYCLES="$2"; shift 2;;
    -h|--help)  sed -n '2,20p' "$0"; exit 0;;
    *) echo "Unknown arg: $1" >&2; exit 2;;
  esac
done

if [ "$SIM" = "verilator" ]; then
  exec bash benchmarks/v6_multiseed/run_verilator_multiseed.sh
fi

mkdir -p "$LOG_DIR"
SUMMARY="$LOG_DIR/summary.csv"
echo "test,load_pm,seed,status,uvm_err,uvm_fatal,pkts_inj,pkts_del,mode_changes,log_file" > "$SUMMARY"

INCDIRS="-Irtl/common -Itb/pkg -Itb/agents -Itb/seq -Itb/env -Itb/tests"
RTL_FILES="rtl/router/input_fifo.v rtl/control/ewma_filter.v rtl/control/congestion_estimator.v rtl/control/hysteresis_controller.v rtl/router/round_robin_arbiter.v rtl/router/route_compute.v rtl/router/route_select.v rtl/router/packet_tracker.v rtl/router/switch_allocator.v rtl/router/crossbar.v rtl/router/noc_router.v rtl/control/drain_detector.v rtl/control/transition_controller.v rtl/control/mode_switch_direct.v rtl/top/noc_top.v"
BENCH_FILES="rtl/bench/performance_monitor.v rtl/bench/traffic_generator.v rtl/bench/packet_sink.v"
TB_FILES="tb/iface/hy_if.sv tb/pkg/hy_pkg.sv tb/tests/hy_tests_pkg.sv tb/env/testbench.sv"

STD_TESTS=(
  hy_smoke_test hy_zero_load_test hy_all_pairs_test hy_flow_test
  hy_phased_test hy_oscillate_test hy_nodrain_test hy_compare_test
  hy_patterns_all_test hy_lengths_test hy_loopback_test hy_bubble_test
  hy_backpressure_test hy_reset_test hy_regress_test
)
KEY_TESTS=(hy_uniform_test hy_transpose_test hy_hotspot_test)

# v6 defaults are already set in rtl/top/noc_top.v, tb/env/test.sv, and tb/env/hy_sva.sv:
#   SWITCH_POLICY=1, DET_VARIANT=2 (oe_x21), ADAPT_MARGIN=2, DUAL=1, USE_EWMA=1, THIGH=160, TLOW=96
echo "=== Compiling v6 UVM snapshot for $SIM ==="
WORK="$LOG_DIR/work_$SIM"
mkdir -p "$WORK"
case "$SIM" in
  xrun)
    xrun -64bit -sv -uvm -timescale 1ns/1ns -access +rw -elaborate \
      $INCDIRS $RTL_FILES $BENCH_FILES $TB_FILES -top test \
      -xmlibdirpath "$WORK/xcelium.d" -log "$LOG_DIR/compile_xrun.log"
    ;;
  vcs)
    vcs -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
      $INCDIRS $RTL_FILES $BENCH_FILES $TB_FILES \
      -o "$WORK/simv" -l "$LOG_DIR/compile_vcs.log"
    ;;
  questa)
    vlib "$WORK/work" >/dev/null 2>&1 || true
    vlog -sv -work "$WORK/work" $INCDIRS $RTL_FILES $BENCH_FILES $TB_FILES -l "$LOG_DIR/compile_questa.log"
    ;;
  *)
    echo "Unknown simulator: $SIM (expected xrun|vcs|questa|verilator)" >&2
    exit 2
    ;;
esac

run_one() {
  local test="$1" seed="$2" load="$3"
  local tag="${test}_s${seed}_l${load}"
  local log="$LOG_DIR/${tag}.log"
  local plus="+UVM_TESTNAME=$test +HY_LOAD=$load +HY_CYCLES=$CYCLES +HY_TIMEOUT=$TIMEOUT"
  echo "--- Running $tag ($SIM) ---"

  set +e
  case "$SIM" in
    xrun)
      xrun -R -xmlibdirpath "$WORK/xcelium.d" -svseed "$seed" $plus -log "$log" >/dev/null 2>&1
      ;;
    vcs)
      "$WORK/simv" +ntb_random_seed="$seed" $plus -l "$log" >/dev/null 2>&1
      ;;
    questa)
      vsim -c -sv_seed "$seed" -lib "$WORK/work" test $plus -do "run -all; quit -f" -l "$log" >/dev/null 2>&1
      ;;
  esac
  local rc=$?
  set -e

  local status="FAIL"
  if grep -q "HYSTERoC TEST PASSED" "$log" 2>/dev/null; then status="PASS"; fi
  local u_err u_fat p_inj p_del m_chg
  u_err=$(grep -oE "UVM_ERROR\s*:\s*[0-9]+" "$log" 2>/dev/null | tail -1 | grep -oE "[0-9]+" || echo "NA")
  u_fat=$(grep -oE "UVM_FATAL\s*:\s*[0-9]+" "$log" 2>/dev/null | tail -1 | grep -oE "[0-9]+" || echo "NA")
  p_inj=$(grep -oE "injected [0-9]+ packets" "$log" 2>/dev/null | tail -1 | grep -oE "[0-9]+" || echo "NA")
  p_del=$(grep -oE "delivered [0-9]+" "$log" 2>/dev/null | tail -1 | grep -oE "[0-9]+" || echo "NA")
  m_chg=$(grep -oE "[0-9]+ mode changes" "$log" 2>/dev/null | tail -1 | grep -oE "[0-9]+" || echo "NA")

  echo "$test,$load,$seed,$status,$u_err,$u_fat,$p_inj,$p_del,$m_chg,$log" >> "$SUMMARY"
  echo "    -> $status (rc=$rc err=$u_err fatal=$u_fat inj=$p_inj del=$p_del sw=$m_chg)"
}

# 1. Standard tests (3 seeds each)
for t in "${STD_TESTS[@]}"; do
  for s in $STD_SEEDS; do
    run_one "$t" "$s" "100"
  done
done

# 2. Key pattern tests (5 seeds each x nominal + high loads)
for t in "${KEY_TESTS[@]}"; do
  for l in $HIGH_LOADS; do
    for s in $KEY_SEEDS; do
      run_one "$t" "$s" "$l"
    done
  done
done

echo "=== DONE: Summary written to $SUMMARY ==="
