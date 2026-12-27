#!/usr/bin/env python3
import json
from collections import defaultdict

import os
BENCH_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
with open(os.path.join(BENCH_DIR, "results/cross_sim_summary.json")) as f:
    data = json.load(f)

idx = {(r["pattern"], r["rho"], r["system"]): r for r in data}
patterns = ["uniform", "transpose", "complement", "hotspot"]
rhos = sorted({r["rho"] for r in data})
systems = ["hy_xy", "hy_v6", "hy_drain", "hy_ewma1t", "hy_raw1t", "nx_xy", "nx_oe", "nx_dyad05"]

total_err = sum(r["errors_sum"] for r in data)
print(f"Total errors across all runs: {total_err}")
drops = [(r["pattern"], r["rho"], r["system"], r["dropped_max"]) for r in data if r["dropped_max"] > 0]
print(f"Runs with dropped packets (source queue depth 64 full): {len(drops)}")
if drops:
    for d in drops[:12]:
        print("  drop:", d)

print("\n=== ZERO/LOW LOAD LATENCY (rho = 0.05) ===")
print(f"{'Pattern':<12} {'System':<11} {'Offered':>8} {'ThrIP':>8} {'ThrNorm':>8} {'AvgLat':>8} {'Sw':>7}")
for p in patterns:
    for s in ["hy_xy", "hy_v6", "hy_drain", "nx_xy", "nx_oe", "nx_dyad05"]:
        r = idx[(p, 0.05, s)]
        print(f"{p:<12} {s:<11} {r['offered_fpc']:>8.4f} {r['thr_ip_mean']:>8.4f} {r['thr_norm_mean']:>8.4f} {r['avg_lat_mean']:>8.2f} {r['switches_mean']:>7.1f}")

print("\n=== NORMALIZED THROUGHPUT (thr_ip / link_bw) & LATENCY BY PATTERN ===")
for p in patterns:
    print(f"\n--- {p.upper()} ---")
    hdr = f"{'rho':>4} | {'HY_XY':>13} | {'HY_V6':>13} | {'HY_DRAIN':>13} | {'NX_XY':>13} | {'NX_OE':>13} | {'NX_DYAD':>13}"
    print(hdr)
    for rho in rhos:
        cols = []
        for s in ["hy_xy", "hy_v6", "hy_drain", "nx_xy", "nx_oe", "nx_dyad05"]:
            r = idx[(p, rho, s)]
            cols.append(f"{r['thr_norm_mean']:.3f}/{r['avg_lat_mean']:>6.1f}")
        print(f"{rho:>4.2f} | " + " | ".join(cols))

print("\n=== SWITCHING / PING-PONG COMPARISON (GLOBAL MODE CHANGES, 20k CYC) ===")
print(f"{'Pattern':<11} {'rho':>4} | {'HY_V6':>12} {'HY_EWMA1T':>12} {'HY_RAW1T':>12} {'HY_DRN':>12} | {'NX_DYAD_G':>12} {'NX_DYAD_R':>10} | {'V6 vs DYAD':>10} {'Adapt% V6/DY':>12}")
for p in patterns:
    for rho in rhos:
        v6 = idx[(p, rho, "hy_v6")]
        e1 = idx[(p, rho, "hy_ewma1t")]
        r1 = idx[(p, rho, "hy_raw1t")]
        dr = idx[(p, rho, "hy_drain")]
        dy = idx[(p, rho, "nx_dyad05")]
        if max(v6["switches_mean"], r1["switches_mean"], dy["switches_mean"]) < 10:
            continue
        ratio = f"{dy['switches_mean']/v6['switches_mean']:.2f}x" if v6["switches_mean"] > 0 else "inf"
        print(f"{p:<11} {rho:>4.2f} | "
              f"{v6['switches_mean']:>5.0f} ({v6['pp50_mean']:>4.0f}) "
              f"{e1['switches_mean']:>5.0f} ({e1['pp50_mean']:>4.0f}) "
              f"{r1['switches_mean']:>5.0f} ({r1['pp50_mean']:>4.0f}) "
              f"{dr['switches_mean']:>5.0f} ({dr['pp50_mean']:>4.0f}) | "
              f"{dy['switches_mean']:>5.0f} ({dy['pp50_mean']:>4.0f}) "
              f"{dy['router_flips_mean']:>10.0f} | "
              f"{ratio:>10} "
              f"{100*v6['adapt_frac_mean']:>5.1f}/{100*dy['adapt_frac_mean']:>5.1f}")

print("\n=== PEAK NORMALIZED THROUGHPUT (max rho=0.05..0.90) & GAIN VS OWN XY ===")
print(f"{'Pattern':<11} | {'HY_XY':>7} {'HY_V6':>7} {'dV6%':>7} {'HY_DRN':>7} {'dDRN%':>7} | {'NX_XY':>7} {'NX_OE':>7} {'dOE%':>7} {'NX_DYAD':>7} {'dDY%':>7}")
for p in patterns:
    def pk(s):
        return max(idx[(p, rho, s)]["thr_norm_mean"] for rho in rhos)
    hy_xy, hy_v6, hy_drn = pk("hy_xy"), pk("hy_v6"), pk("hy_drain")
    nx_xy, nx_oe, nx_dy = pk("nx_xy"), pk("nx_oe"), pk("nx_dyad05")
    print(f"{p:<11} | {hy_xy:>7.4f} {hy_v6:>7.4f} {100*(hy_v6/hy_xy-1):>+6.1f}% {hy_drn:>7.4f} {100*(hy_drn/hy_xy-1):>+6.1f}% | "
          f"{nx_xy:>7.4f} {nx_oe:>7.4f} {100*(nx_oe/nx_xy-1):>+6.1f}% {nx_dy:>7.4f} {100*(nx_dy/nx_xy-1):>+6.1f}%")

print("\n=== EQUAL ABSOLUTE OFFERED LOAD (flits/node/cycle = 0.10, 0.20, 0.30, 0.40) ===")
# For HY: offered = rho -> rho in [0.10, 0.20, 0.30, 0.40]
# For NX: offered = 0.5*rho -> rho in [0.20, 0.40, 0.60, 0.80]
pairs = [(0.10, 0.20), (0.20, 0.40), (0.30, 0.60), (0.40, 0.80)]
print(f"{'Pattern':<11} {'Load':>5} | {'HY_V6 thr/lat':>15} {'HY_XY thr/lat':>15} | {'NX_DY thr/lat':>15} {'NX_XY thr/lat':>15}")
for p in patterns:
    for h_rho, n_rho in pairs:
        hv = idx[(p, h_rho, "hy_v6")]
        hx = idx[(p, h_rho, "hy_xy")]
        nd = idx[(p, n_rho, "nx_dyad05")]
        nx = idx[(p, n_rho, "nx_xy")]
        print(f"{p:<11} {h_rho:>5.2f} | "
              f"{hv['thr_ip_mean']:.3f}/{hv['avg_lat_mean']:>7.1f}  "
              f"{hx['thr_ip_mean']:.3f}/{hx['avg_lat_mean']:>7.1f}  | "
              f"{nd['thr_ip_mean']:.3f}/{nd['avg_lat_mean']:>7.1f}  "
              f"{nx['thr_ip_mean']:.3f}/{nx['avg_lat_mean']:>7.1f}")
