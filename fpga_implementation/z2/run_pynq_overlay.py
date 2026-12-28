#!/usr/bin/env python3
"""
run_pynq_overlay.py : Run HYSTERoC traffic sweeps on PYNQ-Z2 via pynq.Overlay.

Supports both single-instance overlays and the dual-instance button overlay:
  hysteroc_0 = p1p_nodrain_v6
  hysteroc_1 = p4_conv_hybrid

Usage on PYNQ-Z2 (as root / sudo):
  sudo python3 run_pynq_overlay.py --bit hysteroc_pynq_z2.bit --btn-mode --csv-dir ./results
"""

import argparse
import csv
import os
import time

PATTERNS = {
    0: "uniform",
    1: "hotspot",
    2: "transpose",
    3: "complement",
    4: "neighbour",
}

# Register offsets matching fpga_implementation/z2/hysteroc_axi_lite.v
REG_CTRL          = 0x00
REG_TRAFFIC_CFG   = 0x04
REG_SINK_CFG      = 0x08
REG_MAX_PACKETS   = 0x0C
REG_WARMUP        = 0x10
REG_MEASURE       = 0x14
REG_MAGIC_VER     = 0x18
REG_CFG_INFO      = 0x1C
REG_STATUS        = 0x20
REG_NOW           = 0x24
REG_MEAS_CYCLES   = 0x28
REG_SW_TOTAL      = 0x2C
REG_W_SWITCHES    = 0x30
REG_W_TO_ADAPT    = 0x34
REG_W_TO_XY       = 0x38
REG_W_REQ_TOGGLES = 0x3C
REG_W_BLK_STARTS  = 0x40
REG_W_PP0         = 0x44
REG_W_PP1         = 0x48
REG_W_PP2         = 0x4C
REG_W_PP3         = 0x50
REG_W_DWELL_CNT   = 0x54
REG_W_DWELL_LO    = 0x58
REG_W_DWELL_HI    = 0x5C
REG_W_DWELL_MIN   = 0x60
REG_W_DWELL_MAX   = 0x64
REG_W_ADAPT_CYC   = 0x68
REG_W_BLOCKED     = 0x6C
REG_DRAIN_CNT     = 0x70
REG_DRAIN_LO      = 0x74
REG_DRAIN_HI      = 0x78
REG_DRAIN_MIN     = 0x7C
REG_DRAIN_MAX     = 0x80
REG_W_PKTS        = 0x84
REG_W_LAT_TOT_LO  = 0x88
REG_W_LAT_TOT_HI  = 0x8C
REG_W_LAT_NET_LO  = 0x90
REG_W_LAT_NET_HI  = 0x94
REG_W_LAT_MAX     = 0x98
REG_W_INJ_FLITS   = 0x9C
REG_W_EJ_FLITS    = 0xA0
REG_PKTS_TOTAL    = 0xA4
REG_INFLIGHT      = 0xA8
REG_STALL_MAX     = 0xAC
REG_DROPPED_TOTAL = 0xB0
REG_THRESH_INFO   = 0xB4
REG_BTN_STATUS    = 0xB8

BTN_MASK_0 = 0x0100
BTN_MASK_1 = 0x0200
BTN_MASK_2 = 0x0400
BTN_MASK_3 = 0x0800
BTN_MASK_ALL = 0x0F00


def parse_cfg_info(cfg, thresh):
    return {
        "xy_only":       (cfg >> 0) & 0x1,
        "dual":          (cfg >> 1) & 0x1,
        "use_ewma":      (cfg >> 2) & 0x1,
        "switch_policy": (cfg >> 3) & 0x1,
        "det_variant":   (cfg >> 4) & 0x3,
        "adapt_margin":  (cfg >> 6) & 0x3,
        "enable_stats":  (cfg >> 8) & 0x1,
        "thresh_single": (thresh >> 0) & 0xFF,
        "tlow":          (thresh >> 8) & 0xFF,
        "thigh":         (thresh >> 16) & 0xFF,
    }


def read_u48(ip, lo_off, hi_off):
    lo = ip.read(lo_off)
    hi = ip.read(hi_off) & 0xFFFF
    return (hi << 32) | lo


def run_point(ip, pattern, load_permille, warmup, measure, hot_node=0, hot_pct=64, ready_thresh=0xFF):
    # Offered load per node = 4 * rate / 65536 => rate = load_permille * 65536 / 4000
    rate = min(65535, max(0, int(round(load_permille * 65536.0 / 4000.0))))
    traffic_cfg = (
        ((hot_pct & 0xFF) << 24)
        | ((hot_node & 0xF) << 20)
        | ((pattern & 0x7) << 16)
        | (rate & 0xFFFF)
    )

    # Assert soft reset and configure
    ip.write(REG_CTRL, 0x2)
    ip.write(REG_TRAFFIC_CFG, traffic_cfg)
    ip.write(REG_SINK_CFG, ready_thresh & 0xFF)
    ip.write(REG_MAX_PACKETS, 0)
    ip.write(REG_WARMUP, warmup)
    ip.write(REG_MEASURE, measure)

    # Release reset and enable traffic generation
    ip.write(REG_CTRL, 0x1)

    t0 = time.time()
    while True:
        status = ip.read(REG_STATUS)
        if status & 0x1:
            break
        if time.time() - t0 > 10.0:
            raise TimeoutError(f"Measurement timed out (status=0x{status:08x}, now={ip.read(REG_NOW)})")
        time.sleep(0.001)

    # Stop generators cleanly
    ip.write(REG_CTRL, 0x0)

    w_pkts = ip.read(REG_W_PKTS)
    w_ej = ip.read(REG_W_EJ_FLITS)
    w_sw = ip.read(REG_W_SWITCHES)
    w_pp0 = ip.read(REG_W_PP0)
    w_pp1 = ip.read(REG_W_PP1)
    w_pp2 = ip.read(REG_W_PP2)
    w_pp3 = ip.read(REG_W_PP3)
    w_blk = ip.read(REG_W_BLOCKED)
    lat_tot_sum = read_u48(ip, REG_W_LAT_TOT_LO, REG_W_LAT_TOT_HI)
    lat_net_sum = read_u48(ip, REG_W_LAT_NET_LO, REG_W_LAT_NET_HI)
    lat_max = ip.read(REG_W_LAT_MAX)
    dropped = ip.read(REG_DROPPED_TOTAL)
    err_flags = ((status >> 5) & 0x1) | ((status >> 7) & 0xF)

    tput = w_ej / (16.0 * measure)
    mean_tot = (lat_tot_sum / w_pkts) if w_pkts > 0 else 0.0
    mean_net = (lat_net_sum / w_pkts) if w_pkts > 0 else 0.0

    return {
        "pattern": PATTERNS.get(pattern, str(pattern)),
        "load": load_permille / 1000.0,
        "tput": tput,
        "mean_tot_lat": mean_tot,
        "mean_net_lat": mean_net,
        "max_tot_lat": lat_max & 0xFFFF,
        "switches": w_sw,
        "pp50": w_pp0,
        "pp100": w_pp1,
        "pp200": w_pp2,
        "pp400": w_pp3,
        "blocked": w_blk,
        "pkts": w_pkts,
        "dropped": dropped,
        "err_flags": err_flags,
    }


def save_csv(rows, label, csv_dir):
    if not csv_dir:
        return
    os.makedirs(csv_dir, exist_ok=True)
    ts = time.strftime("%Y%m%d_%H%M%S")
    path = os.path.join(csv_dir, f"{label}_{ts}.csv")
    fieldnames = [
        "pattern", "load", "tput", "mean_tot_lat", "mean_net_lat",
        "max_tot_lat", "switches", "pp50", "pp100", "pp200", "pp400",
        "blocked", "pkts", "dropped", "err_flags",
    ]
    with open(path, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fieldnames)
        w.writeheader()
        w.writerows(rows)
    print(f"Saved CSV: {path}")


def run_sweep(ip, label, patterns, loads, warmup, measure, csv_dir=None):
    cfg = parse_cfg_info(ip.read(REG_CFG_INFO), ip.read(REG_THRESH_INFO))
    print(f"\n=== {label} | CFG={cfg} ===")
    print(f"{'Pattern':<11} {'Load':>5} {'Tput':>7} {'TotLat':>8} {'NetLat':>8} {'Sw':>6} {'PP50':>6} {'Blk':>6} {'Drop':>7} {'Err':>4}")
    print("-" * 80)
    rows = []
    for pat in patterns:
        for ld in loads:
            r = run_point(ip, pat, ld, warmup, measure)
            rows.append(r)
            print(
                f"{r['pattern']:<11} {r['load']:>5.2f} {r['tput']:>7.3f} "
                f"{r['mean_tot_lat']:>8.2f} {r['mean_net_lat']:>8.2f} "
                f"{r['switches']:>6d} {r['pp50']:>6d} {r['blocked']:>6d} "
                f"{r['dropped']:>7d} {r['err_flags']:>4d}"
            )
    save_csv(rows, label, csv_dir)
    return rows


def print_comparison(rows_p1p, rows_p4):
    print("\n=== Comparison: p1p_nodrain_v6 vs p4_conv_hybrid ===")
    print(
        f"{'Pattern':<11} {'Load':>5} {'Tp_p1p':>7} {'Tp_p4':>7} "
        f"{'Lat_p1p':>8} {'Lat_p4':>8} {'Sw_p1p':>7} {'Sw_p4':>7} "
        f"{'PP_p1p':>7} {'PP_p4':>7} {'Blk_p1p':>7} {'Blk_p4':>7}"
    )
    print("-" * 102)
    for a, b in zip(rows_p1p, rows_p4):
        print(
            f"{a['pattern']:<11} {a['load']:>5.2f} "
            f"{a['tput']:>7.3f} {b['tput']:>7.3f} "
            f"{a['mean_net_lat']:>8.2f} {b['mean_net_lat']:>8.2f} "
            f"{a['switches']:>7d} {b['switches']:>7d} "
            f"{a['pp50']:>7d} {b['pp50']:>7d} "
            f"{a['blocked']:>7d} {b['blocked']:>7d}"
        )


def verify_magic(ip, name):
    magic = ip.read(REG_MAGIC_VER)
    if magic != 0x48595336:
        raise RuntimeError(f"Unexpected MAGIC_VER on {name}: 0x{magic:08x}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bit", default="hysteroc_pynq_z2.bit", help="Path to PYNQ-Z2 .bit file")
    ap.add_argument("--warmup", type=int, default=2000)
    ap.add_argument("--measure", type=int, default=40000)
    ap.add_argument("--loads", default="200,300,450,600", help="Comma-separated per-mille loads")
    ap.add_argument("--patterns", default="0,2,3,1", help="Comma-separated pattern IDs")
    ap.add_argument("--btn-mode", action="store_true", help="Wait for BTN0-BTN3 presses to trigger sweeps")
    ap.add_argument("--csv-dir", default="", help="Optional directory to save CSV output tables")
    args = ap.parse_args()

    from pynq import Overlay

    ol = Overlay(args.bit)
    ip0 = ol.hysteroc_0
    verify_magic(ip0, "hysteroc_0")
    is_dual = hasattr(ol, "hysteroc_1")
    ip1 = ol.hysteroc_1 if is_dual else None
    if is_dual:
        verify_magic(ip1, "hysteroc_1")

    loads = [int(x) for x in args.loads.split(",")]
    patterns = [int(x) for x in args.patterns.split(",")]
    csv_dir = args.csv_dir if args.csv_dir else None

    if not args.btn_mode:
        print(f"Loaded {args.bit} | dual={is_dual}")
        r0 = run_sweep(ip0, "p1p_nodrain_v6" if is_dual else "hysteroc_0", patterns, loads, args.warmup, args.measure, csv_dir)
        if is_dual:
            r1 = run_sweep(ip1, "p4_conv_hybrid", patterns, loads, args.warmup, args.measure, csv_dir)
            print_comparison(r0, r1)
        return

    if not is_dual:
        raise RuntimeError("--btn-mode expects the dual-instance overlay (hysteroc_0 and hysteroc_1).")

    # Clear any stale button latches before waiting
    ip0.write(REG_BTN_STATUS, BTN_MASK_ALL)
    print(f"Loaded dual overlay {args.bit}.")
    print("Waiting for PYNQ-Z2 pushbuttons:")
    print("  BTN0 -> p1p_nodrain_v6 sweep")
    print("  BTN1 -> p4_conv_hybrid sweep")
    print("  BTN2 -> run both + comparison table")
    print("  BTN3 -> exit")

    try:
        while True:
            btn_st = ip0.read(REG_BTN_STATUS)
            latched = btn_st & BTN_MASK_ALL
            if latched & BTN_MASK_3:
                ip0.write(REG_BTN_STATUS, BTN_MASK_3)
                print("\nBTN3 pressed — exiting.")
                break
            if latched & BTN_MASK_2:
                r0 = run_sweep(ip0, "p1p_nodrain_v6", patterns, loads, args.warmup, args.measure, csv_dir)
                r1 = run_sweep(ip1, "p4_conv_hybrid", patterns, loads, args.warmup, args.measure, csv_dir)
                print_comparison(r0, r1)
                ip0.write(REG_BTN_STATUS, BTN_MASK_ALL)
                print("\nReady for next button press...")
            elif latched & BTN_MASK_0:
                run_sweep(ip0, "p1p_nodrain_v6", patterns, loads, args.warmup, args.measure, csv_dir)
                ip0.write(REG_BTN_STATUS, BTN_MASK_0)
                print("\nReady for next button press...")
            elif latched & BTN_MASK_1:
                run_sweep(ip1, "p4_conv_hybrid", patterns, loads, args.warmup, args.measure, csv_dir)
                ip0.write(REG_BTN_STATUS, BTN_MASK_1)
                print("\nReady for next button press...")
            time.sleep(0.02)
    except KeyboardInterrupt:
        print("\nInterrupted — exiting.")


if __name__ == "__main__":
    main()
