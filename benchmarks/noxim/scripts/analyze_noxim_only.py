#!/usr/bin/env python3
import json
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.ticker as mticker
import numpy as np

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BENCH_DIR = os.path.dirname(SCRIPT_DIR)
OUT_DIR = os.path.join(BENCH_DIR, "plots")
os.makedirs(OUT_DIR, exist_ok=True)

with open(os.path.join(BENCH_DIR, "results/noxim_only_summary.json")) as f:
    data = json.load(f)

idx = {(r["pattern"], r["rho"], r["alg"]): r for r in data}
PATTERNS = ["uniform", "transpose", "complement", "hotspot"]
PAT_TITLES = {
    "uniform": "Uniform Random",
    "transpose": "Transpose (no diagonal)",
    "complement": "Complement (3-x, 3-y)",
    "hotspot": "Hotspot (node 5, 25%)",
}
RHOS = sorted({r["rho"] for r in data})

# --- Text Summary ---
print("=== PEAK NORMALIZED THROUGHPUT (thr_ip / 0.50) — SAME NOXIM 4x4 (3 seeds) ===")
print(f"{'Pattern':<11} | {'XY':>6} {'OE':>6} {'DYAD':>6} {'HY_BS':>6} {'HY_V6':>6} | {'V6/XY':>7} {'V6/DY':>7}")
for p in PATTERNS:
    def pk(a): return max(idx[(p, r, a)]["thr_norm_mean"] for r in RHOS)
    xy, oe, dy, bs, v6 = pk("XY"), pk("ODD_EVEN"), pk("DYAD_05"), pk("HYSTEROC_BASE"), pk("HYSTEROC_V6")
    print(f"{p:<11} | {xy:>6.3f} {oe:>6.3f} {dy:>6.3f} {bs:>6.3f} {v6:>6.3f} | {100*(v6/xy-1):>+6.1f}% {100*(v6/dy-1):>+6.1f}%")

print("\n=== RAW THROUGHPUT (flits/cycle/IP, max=0.50) & LATENCY AT KEY PRE-SAT LOADS ===")
for p in PATTERNS:
    print(f"\n--- {p.upper()} ---")
    print(f"{'rho':>4} {'pir':>7} | {'XY':>12} | {'OE':>12} | {'DYAD_05':>12} | {'HY_BASE':>12} | {'HY_V6':>12}")
    for rho in RHOS:
        pir = idx[(p, rho, "XY")]["pir"]
        cols = []
        for a in ["XY", "ODD_EVEN", "DYAD_05", "HYSTEROC_BASE", "HYSTEROC_V6"]:
            x = idx[(p, rho, a)]
            cols.append(f"{x['thr_ip_mean']:.3f}/{x['avg_lat_mean']:>6.1f}")
        print(f"{rho:>4.2f} {pir:>7.4f} | " + " | ".join(cols))

print("\n=== SWITCHING / PING-PONG (20k cyc, mean of 3 seeds, GLOBAL MODE FLIPS) ===")
print(f"{'Pattern':<11} {'rho':>4} | {'HY_V6':>11} {'HY_BASE':>11} {'HY_EWMA1T':>11} {'HY_RAW1T':>11} {'DYAD_G':>11} | {'DY/V6':>6} {'Adapt% V6/DY':>12}")
for p in PATTERNS:
    for rho in RHOS:
        v6 = idx[(p, rho, "HYSTEROC_V6")]
        bs = idx[(p, rho, "HYSTEROC_BASE")]
        e1 = idx[(p, rho, "HYSTEROC_EWMA1T")]
        r1 = idx[(p, rho, "HYSTEROC_RAW1T")]
        dy = idx[(p, rho, "DYAD_05")]
        if max(v6["flips_mean"], r1["flips_mean"], dy["flips_mean"]) < 10:
            continue
        rat = f"{dy['flips_mean']/v6['flips_mean']:.1f}x" if v6["flips_mean"] > 0 else "inf"
        print(f"{p:<11} {rho:>4.2f} | "
              f"{v6['flips_mean']:>5.0f}({v6['pp50_mean']:>4.0f}) "
              f"{bs['flips_mean']:>5.0f}({bs['pp50_mean']:>4.0f}) "
              f"{e1['flips_mean']:>5.0f}({e1['pp50_mean']:>4.0f}) "
              f"{r1['flips_mean']:>5.0f}({r1['pp50_mean']:>4.0f}) "
              f"{dy['flips_mean']:>5.0f}({dy['pp50_mean']:>4.0f}) | "
              f"{rat:>6} {100*v6['adapt_frac_mean']:>5.1f}/{100*dy['adapt_frac_mean']:>5.1f}")

print("\n=== LOW LOAD LATENCY (rho=0.05, pir=0.00625) ===")
for p in PATTERNS:
    vals = {a: idx[(p, 0.05, a)]["avg_lat_mean"] for a in ["XY", "ODD_EVEN", "DYAD_05", "HYSTEROC_BASE", "HYSTEROC_V6"]}
    print(f"{p:<11} | " + " | ".join(f"{a}={v:.2f}" for a, v in vals.items()))

# --- Plots ---
plt.rcParams.update({
    "figure.facecolor": "white",
    "axes.facecolor": "#fbfcfd",
    "axes.edgecolor": "#cbd5e1",
    "axes.grid": True,
    "grid.color": "#e2e8f0",
    "grid.linewidth": 0.7,
    "font.size": 10,
    "axes.titlesize": 11.5,
    "axes.titleweight": "bold",
    "axes.labelsize": 10,
    "legend.fontsize": 8.8,
    "savefig.dpi": 200,
})

STYLE = {
    "HYSTEROC_V6":   dict(label="HYSTEROC_V6 (EWMA+Hyst+x21+m2)", color="#1d4ed8", ls="-",  marker="o", lw=2.4, ms=5.3, zorder=6),
    "HYSTEROC_BASE": dict(label="HYSTEROC_BASE (EWMA+Hyst only)",   color="#0ea5e9", ls="--", marker="s", lw=1.9, ms=4.5, zorder=5),
    "DYAD_05":       dict(label="DYAD 0.5 (BUFFER_LEVEL)",          color="#dc2626", ls="-",  marker="D", lw=2.0, ms=4.5, zorder=4),
    "ODD_EVEN":      dict(label="ODD_EVEN (BUFFER_LEVEL)",          color="#f59e0b", ls="-.", marker="v", lw=1.7, ms=4.4, zorder=3),
    "XY":            dict(label="XY (deterministic)",               color="#334155", ls=":",  marker="^", lw=1.8, ms=4.4, zorder=2),
}

def save_and_copy(fig, fname):
    p = os.path.join(OUT_DIR, fname)
    fig.savefig(p, bbox_inches="tight")
    plt.close(fig)
    print("Saved", fname)

# Fig A: Same-simulator Throughput (flits/cycle/IP)
fig, axes = plt.subplots(2, 2, figsize=(11.5, 8.2), sharex=True)
for ax, pat in zip(axes.flat, PATTERNS):
    xs = [idx[(pat, r, "XY")]["offered_fpc"] for r in RHOS]
    slope = 0.75 if pat == "transpose" else 1.0
    xi = np.linspace(min(xs)*0.8, max(xs)*1.03, 200)
    ax.plot(xi, xi * slope, color="#94a3b8", ls="--", lw=1.0, alpha=0.65)
    for a in ["HYSTEROC_V6", "HYSTEROC_BASE", "DYAD_05", "ODD_EVEN", "XY"]:
        ys = [idx[(pat, r, a)]["thr_ip_mean"] for r in RHOS]
        ax.plot(xs, ys, **STYLE[a])
    ax.set_title(PAT_TITLES[pat])
    ax.set_ylim(0, 0.32 if pat != "hotspot" else 0.15)
    if pat in ("complement", "hotspot"):
        ax.set_xlabel("Offered Load (flits/cycle/IP; Noxim ABP link cap = 0.50)")
    if pat in ("uniform", "complement"):
        ax.set_ylabel("Throughput (flits/cycle/IP)")
handles, labels = axes[0, 0].get_legend_handles_labels()
fig.legend(handles, labels, loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=3, frameon=True, edgecolor="#cbd5e1")
fig.suptitle("Same-Simulator Noxim 4×4 Benchmark — Throughput vs. Load (3 seeds, buf=4, 4-flit)", y=1.07, fontsize=13, fontweight="bold")
fig.tight_layout()
save_and_copy(fig, "nx_fig1_throughput.png")

# Fig B: Same-simulator Latency (log-y)
fig, axes = plt.subplots(2, 2, figsize=(11.5, 8.2), sharex=True)
for ax, pat in zip(axes.flat, PATTERNS):
    xs = [idx[(pat, r, "XY")]["offered_fpc"] for r in RHOS]
    for a in ["HYSTEROC_V6", "HYSTEROC_BASE", "DYAD_05", "ODD_EVEN", "XY"]:
        ys = [idx[(pat, r, a)]["avg_lat_mean"] for r in RHOS]
        ax.plot(xs, ys, **STYLE[a])
    ax.set_yscale("log")
    ax.set_ylim(6, 12000)
    ax.yaxis.set_major_formatter(mticker.ScalarFormatter())
    ax.set_yticks([10, 20, 50, 100, 500, 1000, 5000])
    ax.set_title(PAT_TITLES[pat])
    if pat in ("complement", "hotspot"):
        ax.set_xlabel("Offered Load (flits/cycle/IP)")
    if pat in ("uniform", "complement"):
        ax.set_ylabel("Mean Packet Delay (cycles, log scale)")
handles, labels = axes[0, 0].get_legend_handles_labels()
fig.legend(handles, labels, loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=3, frameon=True, edgecolor="#cbd5e1")
fig.suptitle("Same-Simulator Noxim 4×4 Benchmark — Mean Packet Delay vs. Load (3 seeds)", y=1.07, fontsize=13, fontweight="bold")
fig.tight_layout()
save_and_copy(fig, "nx_fig2_latency.png")

# Fig C: Global Mode-Switching Bars (all inside Noxim!)
SW_ALGS = [
    ("HYSTEROC_V6",     "HYSTEROC_V6 (Hyst+x21+m2)", "#1d4ed8"),
    ("HYSTEROC_BASE",   "HYSTEROC_BASE (Hyst only)", "#0ea5e9"),
    ("HYSTEROC_EWMA1T", "EWMA 1-threshold (128)",    "#7c3aed"),
    ("HYSTEROC_RAW1T",  "Raw 1-threshold (128)",     "#f59e0b"),
    ("DYAD_05",         "DYAD 0.5 (Global OR)",      "#dc2626"),
]
SW_RHOS = {
    "uniform":    [0.05, 0.10, 0.20, 0.30, 0.40],
    "transpose":  [0.05, 0.10, 0.20, 0.30, 0.40],
    "complement": [0.05, 0.10, 0.20, 0.30],
    "hotspot":    [0.05, 0.10, 0.20],
}
fig, axes = plt.subplots(2, 2, figsize=(12.2, 8.4))
for ax, pat in zip(axes.flat, PATTERNS):
    rlist = SW_RHOS[pat]
    x = np.arange(len(rlist))
    w = 0.155
    offsets = np.linspace(-2*w, 2*w, len(SW_ALGS))
    y_max = max(idx[(pat, r, a)]["flips_mean"] for r in rlist for a, _, _ in SW_ALGS)
    for off, (alg, label, col) in zip(offsets, SW_ALGS):
        vals = [idx[(pat, r, alg)]["flips_mean"] for r in rlist]
        errs = [idx[(pat, r, alg)]["flips_sd"] for r in rlist]
        ax.bar(x + off, vals, width=w, yerr=errs, capsize=2, color=col, label=label, edgecolor="white", linewidth=0.5, error_kw=dict(lw=0.8, ecolor="#334155"))
        target_rho = 0.20 if pat in ("hotspot", "complement") else 0.30
        if alg == "HYSTEROC_V6" and target_rho in rlist:
            ti = rlist.index(target_rho)
            dy_v = idx[(pat, target_rho, "DYAD_05")]["flips_mean"]
            v6_v = vals[ti]
            if v6_v > 0 and dy_v > 0:
                y_txt = min(y_max * 1.07, max(v6_v + y_max * 0.28, y_max * 0.65))
                if pat == "hotspot":
                    y_txt = v6_v + y_max * 0.26
                ax.annotate(f"{dy_v/v6_v:.1f}× fewer\nvs DYAD",
                            xy=(x[ti] + off, v6_v), xytext=(x[ti] + off, y_txt),
                            fontsize=7.3, fontweight="bold", color="#1e3a8a", ha="center", va="bottom",
                            bbox=dict(facecolor="white", edgecolor="#93c5fd", boxstyle="round,pad=0.22", alpha=0.95),
                            arrowprops=dict(arrowstyle="->", color="#1d4ed8", lw=1.0))
    ax.set_xticks(x)
    ax.set_xticklabels([f"ρ={r:.2f}\n({0.5*r:.2f} f/n/c)" for r in rlist], fontsize=8.5)
    ax.set_title(PAT_TITLES[pat])
    ax.set_ylabel("Global Mode Switches / 20k cyc")
    ax.set_ylim(0, y_max * 1.22)
handles, labels = axes[0, 0].get_legend_handles_labels()
fig.legend(handles, labels, loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=5, frameon=True, edgecolor="#cbd5e1", fontsize=8.2)
fig.suptitle("Same-Simulator Noxim 4×4 — Mode-Switching Instability (mean ± SD, 3 seeds)", y=1.07, fontsize=13, fontweight="bold")
fig.tight_layout()
save_and_copy(fig, "nx_fig3_switching.png")
