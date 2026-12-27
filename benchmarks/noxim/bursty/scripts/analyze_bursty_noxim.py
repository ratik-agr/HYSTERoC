#!/usr/bin/env python3
"""
Analyze and plot results from run_bursty_noxim.py (constant-mean 2-state
Markov-modulated ON/OFF bursty traffic sweep in patched Noxim, HYSTERoC v6).
"""
import json
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.ticker as mticker
import numpy as np

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BURSTY_DIR = os.path.dirname(SCRIPT_DIR)
RES_PATH = os.path.join(BURSTY_DIR, "results/bursty_summary.json")
OUT_DIR = os.path.join(BURSTY_DIR, "plots")
os.makedirs(OUT_DIR, exist_ok=True)

with open(RES_PATH) as f:
    data = json.load(f)

idx = {(r["pattern"], r["rho"], r["burst_pkts"], r["alg"]): r for r in data}
PATTERNS = ["uniform", "transpose", "complement", "hotspot"]
PAT_TITLES = {
    "uniform": "Uniform Random",
    "transpose": "Transpose (no diagonal)",
    "complement": "Complement (3-x, 3-y)",
    "hotspot": "Hotspot (node 5, 25%)",
}
RHOS = sorted({r["rho"] for r in data})
BURSTS = sorted({r["burst_pkts"] for r in data})

# --- Text Tables ---
print("=== MARKOV PARAMETERS (rho=0.10, 0.30, 0.50; pi = 0.125*rho) ===")
for rho in RHOS:
    for l_on in BURSTS:
        x = idx[("uniform", rho, l_on, "HYSTEROC_V6")]
        print(f"rho={rho:.2f} (off={x['offered_fpc']:.4f}) L_ON={l_on:>2} ({l_on*4:>2} flits) "
              f"R={x['markov_r']:.6f} Q={x['markov_q']:.6f}")

for rho in RHOS:
    print(f"\n=== GLOBAL MODE SWITCHES (pp50) & DYAD/V6 RATIO — rho={rho:.2f} (20k cyc, 3 seeds) ===")
    print(f"{'Pattern':<11} {'L':>2} | {'HY_V6':>12} {'EWMA1T':>12} {'RAW1T':>12} {'DYAD_05':>12} | {'DY/V6':>6} {'V6_ad%':>6} {'DY_ad%':>6} {'R_flips(V6/DY)':>15}")
    for pat in PATTERNS:
        for l_on in BURSTS:
            v6 = idx[(pat, rho, l_on, "HYSTEROC_V6")]
            e1 = idx[(pat, rho, l_on, "HYSTEROC_EWMA1T")]
            r1 = idx[(pat, rho, l_on, "HYSTEROC_RAW1T")]
            dy = idx[(pat, rho, l_on, "DYAD_05")]
            rat = f"{dy['flips_mean']/v6['flips_mean']:.1f}x" if v6["flips_mean"] > 0 else ("inf" if dy["flips_mean"] > 0 else "—")
            print(f"{pat:<11} {l_on:>2} | "
                  f"{v6['flips_mean']:>5.0f} ({v6['pp50_mean']:>4.0f}) "
                  f"{e1['flips_mean']:>5.0f} ({e1['pp50_mean']:>4.0f}) "
                  f"{r1['flips_mean']:>5.0f} ({r1['pp50_mean']:>4.0f}) "
                  f"{dy['flips_mean']:>5.0f} ({dy['pp50_mean']:>4.0f}) | "
                  f"{rat:>6} {100*v6['adapt_frac_mean']:>5.1f}% {100*dy['adapt_frac_mean']:>5.1f}% "
                  f"{v6['router_flips_mean']:>7.0f}/{dy['router_flips_mean']:<7.0f}")

for rho in RHOS:
    print(f"\n=== MEAN LATENCY (cycles ± SD) — rho={rho:.2f} ===")
    print(f"{'Pattern':<11} {'L':>2} | {'XY':>14} | {'ODD_EVEN':>14} | {'DYAD_05':>14} | {'HYSTEROC_V6':>14}")
    for pat in PATTERNS:
        for l_on in BURSTS:
            cols = []
            for a in ["XY", "ODD_EVEN", "DYAD_05", "HYSTEROC_V6"]:
                x = idx[(pat, rho, l_on, a)]
                cols.append(f"{x['avg_lat_mean']:>7.1f}±{x['avg_lat_sd']:>5.1f}")
            print(f"{pat:<11} {l_on:>2} | " + " | ".join(cols))

for rho in RHOS:
    print(f"\n=== THROUGHPUT (thr_ip / thr_norm) — rho={rho:.2f} ===")
    print(f"{'Pattern':<11} {'L':>2} | {'XY':>13} | {'ODD_EVEN':>13} | {'DYAD_05':>13} | {'HYSTEROC_V6':>13} | {'V6/XY':>7} {'V6/DY':>7}")
    for pat in PATTERNS:
        for l_on in BURSTS:
            cols = []
            vals = {}
            for a in ["XY", "ODD_EVEN", "DYAD_05", "HYSTEROC_V6"]:
                x = idx[(pat, rho, l_on, a)]
                vals[a] = x["thr_norm_mean"]
                cols.append(f"{x['thr_ip_mean']:.3f} ({x['thr_norm_mean']:.3f})")
            d_xy = 100 * (vals["HYSTEROC_V6"] / vals["XY"] - 1) if vals["XY"] > 0 else 0.0
            d_dy = 100 * (vals["HYSTEROC_V6"] / vals["DYAD_05"] - 1) if vals["DYAD_05"] > 0 else 0.0
            print(f"{pat:<11} {l_on:>2} | " + " | ".join(cols) + f" | {d_xy:>+6.1f}% {d_dy:>+6.1f}%")

# --- Plot Styling ---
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
    "legend.fontsize": 8.6,
    "savefig.dpi": 200,
})

def save_fig(fig, name):
    path = os.path.join(OUT_DIR, name)
    fig.savefig(path, bbox_inches="tight")
    plt.close(fig)
    print(f"Saved {name}")

BURST_LABELS = [f"L={l}\n(Poisson)" if l == 1 else f"L={l}\n({l*4} flits)" for l in BURSTS]

# --- Fig 1: Global Mode Switches vs Burst Length at mid-load rho = 0.30 (bars) ---
SW_ALGS = [
    ("HYSTEROC_V6",     "HYSTEROC_V6 (EWMA+Hyst+x21+m2)", "#1d4ed8"),
    ("HYSTEROC_EWMA1T", "EWMA 1-threshold (128)",         "#7c3aed"),
    ("HYSTEROC_RAW1T",  "Raw 1-threshold (128)",          "#f59e0b"),
    ("DYAD_05",         "DYAD 0.5 (Global OR)",           "#dc2626"),
]
fig, axes = plt.subplots(2, 2, figsize=(12.2, 8.4))
rho_sw = 0.30
for ax, pat in zip(axes.flat, PATTERNS):
    # Plot pre-saturation load where switching actually occurs (complement & hotspot saturate by rho=0.30)
    plot_rho = 0.10 if pat in ("hotspot", "complement") else rho_sw
    x = np.arange(len(BURSTS))
    w = 0.19
    offsets = np.linspace(-1.5 * w, 1.5 * w, len(SW_ALGS))
    y_max = max(idx[(pat, plot_rho, l, a)]["flips_mean"] + idx[(pat, plot_rho, l, a)]["flips_sd"]
                for l in BURSTS for a, _, _ in SW_ALGS)
    y_max = max(y_max, 10.0)
    for off, (alg, label, col) in zip(offsets, SW_ALGS):
        vals = [idx[(pat, plot_rho, l, alg)]["flips_mean"] for l in BURSTS]
        errs = [idx[(pat, plot_rho, l, alg)]["flips_sd"] for l in BURSTS]
        ax.bar(x + off, vals, width=w, yerr=errs, capsize=2, color=col, label=label,
               edgecolor="white", linewidth=0.5, error_kw=dict(lw=0.8, ecolor="#334155"))
        if alg == "HYSTEROC_V6":
            li = len(BURSTS) - 1
            dy_v = idx[(pat, plot_rho, BURSTS[li], "DYAD_05")]["flips_mean"]
            v6_v = vals[li]
            if v6_v > 0 and dy_v > 0:
                y_txt = min(y_max * 1.03, max(v6_v + errs[li] + y_max * 0.28, y_max * 0.56))
                ax.annotate(f"{dy_v/v6_v:.1f}× fewer\nvs DYAD",
                            xy=(x[li] + off, v6_v + errs[li]), xytext=(x[li] + off + 0.08, y_txt),
                            fontsize=7.6, fontweight="bold", color="#1e3a8a", ha="center", va="bottom",
                            bbox=dict(facecolor="white", edgecolor="#93c5fd", boxstyle="round,pad=0.22", alpha=0.95),
                            arrowprops=dict(arrowstyle="->", color="#1d4ed8", lw=1.0))
    ax.set_xticks(x)
    ax.set_xticklabels(BURST_LABELS, fontsize=8.8)
    ax.set_title(f"{PAT_TITLES[pat]}  (ρ = {plot_rho:.2f})")
    ax.set_ylabel("Global Mode Switches / 20k cyc")
    ax.set_ylim(0, y_max * 1.24)
handles, labels = axes[0, 0].get_legend_handles_labels()
fig.legend(handles, labels, loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=4,
           frameon=True, edgecolor="#cbd5e1", fontsize=8.4)
fig.suptitle("Bursty Markov-Modulated Noxim 4×4 — Mode Switches vs. Burst Length (mean ± SD, 3 seeds)",
             y=1.07, fontsize=13, fontweight="bold")
fig.tight_layout()
save_fig(fig, "bursty_fig1_switching.png")

# --- Fig 2: Mean Packet Latency vs Burst Length at mid-load rho = 0.30 (log scale) ---
LINE_STYLE = {
    "HYSTEROC_V6": dict(label="HYSTEROC_V6 (EWMA+Hyst+x21+m2)", color="#1d4ed8", ls="-",  marker="o", lw=2.4, ms=5.8, zorder=6),
    "DYAD_05":     dict(label="DYAD 0.5 (BUFFER_LEVEL)",          color="#dc2626", ls="-",  marker="D", lw=2.0, ms=4.9, zorder=4),
    "ODD_EVEN":    dict(label="ODD_EVEN (BUFFER_LEVEL)",          color="#f59e0b", ls="-.", marker="v", lw=1.8, ms=4.8, zorder=3),
    "XY":          dict(label="XY (deterministic)",               color="#334155", ls=":",  marker="^", lw=1.9, ms=4.8, zorder=2),
}
fig, axes = plt.subplots(2, 2, figsize=(11.5, 8.2), sharex=True)
x = np.arange(len(BURSTS))
for ax, pat in zip(axes.flat, PATTERNS):
    plot_rho = 0.10 if pat == "hotspot" else 0.30
    for a in ["HYSTEROC_V6", "DYAD_05", "ODD_EVEN", "XY"]:
        ys = [idx[(pat, plot_rho, l, a)]["avg_lat_mean"] for l in BURSTS]
        es = [idx[(pat, plot_rho, l, a)]["avg_lat_sd"] for l in BURSTS]
        ax.errorbar(x, ys, yerr=es, capsize=3, elinewidth=1.0, **LINE_STYLE[a])
    ax.set_yscale("log")
    ax.yaxis.set_major_formatter(mticker.ScalarFormatter())
    ax.set_xticks(x)
    ax.set_xticklabels(BURST_LABELS, fontsize=8.8)
    ax.set_title(f"{PAT_TITLES[pat]}  (ρ = {plot_rho:.2f})")
    if pat in ("complement", "hotspot"):
        ax.set_xlabel("Mean Burst Length L_ON (packets; constant mean rate)")
    if pat in ("uniform", "complement"):
        ax.set_ylabel("Mean Packet Delay (cycles, log scale)")
    ymin = min(idx[(pat, plot_rho, l, a)]["avg_lat_mean"] for l in BURSTS for a in LINE_STYLE)
    ymax = max(idx[(pat, plot_rho, l, a)]["avg_lat_mean"] for l in BURSTS for a in LINE_STYLE)
    ax.set_ylim(max(5, ymin * 0.75), ymax * 1.45)
handles, labels = axes[0, 0].get_legend_handles_labels()
fig.legend(handles, labels, loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=4,
           frameon=True, edgecolor="#cbd5e1", fontsize=8.5)
fig.suptitle("Bursty Markov-Modulated Noxim 4×4 — Mean Packet Delay vs. Burst Length (mean ± SD, 3 seeds)",
             y=1.07, fontsize=13, fontweight="bold")
fig.tight_layout()
save_fig(fig, "bursty_fig2_latency.png")

# --- Fig 3: Normalized Throughput at High Load rho = 0.50 vs Burst Length ---
fig, axes = plt.subplots(2, 2, figsize=(11.5, 8.2), sharex=True)
for ax, pat in zip(axes.flat, PATTERNS):
    for a in ["HYSTEROC_V6", "DYAD_05", "ODD_EVEN", "XY"]:
        ys = [idx[(pat, 0.50, l, a)]["thr_norm_mean"] for l in BURSTS]
        ax.plot(x, ys, **LINE_STYLE[a])
    ax.set_xticks(x)
    ax.set_xticklabels(BURST_LABELS, fontsize=8.8)
    ax.set_title(f"{PAT_TITLES[pat]}  (ρ = 0.50, high load)")
    vals_all = [idx[(pat, 0.50, l, a)]["thr_norm_mean"] for l in BURSTS for a in LINE_STYLE]
    pad = max(0.03, (max(vals_all) - min(vals_all)) * 0.35)
    ax.set_ylim(max(0.0, min(vals_all) - pad), min(0.75, max(vals_all) + pad))
    if pat in ("complement", "hotspot"):
        ax.set_xlabel("Mean Burst Length L_ON (packets; constant mean rate)")
    if pat in ("uniform", "complement"):
        ax.set_ylabel("Normalized Throughput (thr_ip / 0.50)")
handles, labels = axes[0, 0].get_legend_handles_labels()
fig.legend(handles, labels, loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=4,
           frameon=True, edgecolor="#cbd5e1", fontsize=8.5)
fig.suptitle("Bursty Markov-Modulated Noxim 4×4 — High-Load Throughput vs. Burst Length (ρ = 0.50, 3 seeds)",
             y=1.07, fontsize=13, fontweight="bold")
fig.tight_layout()
save_fig(fig, "bursty_fig3_throughput.png")
