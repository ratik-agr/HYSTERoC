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

with open(os.path.join(BENCH_DIR, "results/cross_sim_summary.json")) as f:
    data = json.load(f)

idx = {(r["pattern"], r["rho"], r["system"]): r for r in data}
PATTERNS = ["uniform", "transpose", "complement", "hotspot"]
PAT_TITLES = {
    "uniform": "Uniform Random",
    "transpose": "Transpose (no diagonal)",
    "complement": "Complement (3-x, 3-y)",
    "hotspot": "Hotspot (node 5, 25%)",
}
RHOS = sorted({r["rho"] for r in data})

# Clean, accessible publication palette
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
    "hy_v6":     dict(label="HYSTERoC v6 (Hyst, no-drain)", color="#1d4ed8", ls="-",  marker="o", lw=2.3, ms=5.2, zorder=5),
    "hy_drain":  dict(label="HYSTERoC drain-and-switch",    color="#0ea5e9", ls="--", marker="s", lw=1.8, ms=4.5, zorder=4),
    "hy_xy":     dict(label="HYSTERoC XY baseline",         color="#334155", ls=":",  marker="^", lw=1.7, ms=4.3, zorder=3),
    "nx_dyad05": dict(label="Noxim DYAD 0.5 (BUFFER_LEVEL)", color="#dc2626", ls="-",  marker="D", lw=2.0, ms=4.6, zorder=4),
    "nx_oe":     dict(label="Noxim Odd-Even (BUFFER_LEVEL)", color="#f59e0b", ls="-.", marker="v", lw=1.7, ms=4.5, zorder=3),
    "nx_xy":     dict(label="Noxim XY baseline",             color="#64748b", ls=":",  marker="x", lw=1.6, ms=4.8, zorder=2),
}

def save_and_copy(fig, fname):
    p = os.path.join(OUT_DIR, fname)
    fig.savefig(p, bbox_inches="tight")
    plt.close(fig)
    print("Saved", fname)

# ---------------------------------------------------------------------------
# Fig 1: Normalized Throughput vs Normalized Offered Load (2x2)
# ---------------------------------------------------------------------------
fig, axes = plt.subplots(2, 2, figsize=(11.5, 8.2), sharex=True, sharey=False)
for ax, pat in zip(axes.flat, PATTERNS):
    # Ideal line (note transpose has 12/16 active nodes => max slope 0.75)
    slope = 0.75 if pat == "transpose" else 1.0
    xs_id = np.linspace(0.02, 0.93, 200)
    ax.plot(xs_id, xs_id * slope, color="#94a3b8", ls="--", lw=1.0, alpha=0.65, label=f"Ideal ({slope:.2f}×ρ)" if pat == "transpose" else "Ideal (y=ρ)")
    for sysname in ["hy_v6", "hy_drain", "hy_xy", "nx_dyad05", "nx_oe", "nx_xy"]:
        ys = [idx[(pat, r, sysname)]["thr_norm_mean"] for r in RHOS]
        ax.plot(RHOS, ys, **STYLE[sysname])
    ax.set_title(PAT_TITLES[pat])
    ax.set_xlim(0.02, 0.93)
    ax.set_ylim(0, 0.64 if pat != "hotspot" else 0.30)
    if pat in ("complement", "hotspot"):
        ax.set_xlabel("Normalized Offered Load (ρ = offered / link_bw)")
    if pat in ("uniform", "complement"):
        ax.set_ylabel("Normalized Throughput (thr_ip / link_bw)")

handles, labels = axes[0, 0].get_legend_handles_labels()
# Deduplicate ideal label cleanly
fig.legend(handles[1:], labels[1:], loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=3, frameon=True, edgecolor="#cbd5e1")
fig.suptitle("HYSTERoC vs. Noxim — Normalized Throughput vs. Offered Load (4×4 Mesh, 4-flit, buf=4)", y=1.07, fontsize=13, fontweight="bold")
fig.tight_layout()
save_and_copy(fig, "fig1_throughput_vs_load.png")

# ---------------------------------------------------------------------------
# Fig 2: Mean Packet Latency vs Normalized Offered Load (Log-Y, 2x2)
# ---------------------------------------------------------------------------
fig, axes = plt.subplots(2, 2, figsize=(11.5, 8.2), sharex=True, sharey=False)
for ax, pat in zip(axes.flat, PATTERNS):
    for sysname in ["hy_v6", "hy_drain", "hy_xy", "nx_dyad05", "nx_oe", "nx_xy"]:
        ys = [idx[(pat, r, sysname)]["avg_lat_mean"] for r in RHOS]
        ax.plot(RHOS, ys, **STYLE[sysname])
    ax.set_yscale("log")
    ax.set_title(PAT_TITLES[pat])
    ax.set_xlim(0.02, 0.93)
    ax.set_ylim(6, 12000)
    ax.yaxis.set_major_formatter(mticker.ScalarFormatter())
    ax.set_yticks([10, 20, 50, 100, 500, 1000, 5000])
    if pat in ("complement", "hotspot"):
        ax.set_xlabel("Normalized Offered Load (ρ = offered / link_bw)")
    if pat in ("uniform", "complement"):
        ax.set_ylabel("Mean Packet Latency (cycles, log scale)")

handles, labels = axes[0, 0].get_legend_handles_labels()
fig.legend(handles, labels, loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=3, frameon=True, edgecolor="#cbd5e1")
fig.suptitle("HYSTERoC vs. Noxim — Mean Packet Latency vs. Offered Load", y=1.07, fontsize=13, fontweight="bold")
fig.text(0.5, -0.02,
         "Note: Above saturation, HYSTERoC's finite 64-pkt source queue caps measured latency (~500–1,100 cyc; excess dropped), "
         "whereas Noxim's unbounded queue grows linearly (~3,000–7,600 cyc). Compare latency strictly below saturation.",
         ha="center", fontsize=8.8, color="#475569", style="italic")
fig.tight_layout()
save_and_copy(fig, "fig2_latency_vs_load.png")

# ---------------------------------------------------------------------------
# Fig 3: Global Mode-Switching Bars (HYSTERoC ablations vs Noxim DYAD_G)
# ---------------------------------------------------------------------------
SW_SYSTEMS = [
    ("hy_v6",     "HY_V6 (EWMA+Hyst)",   "#1d4ed8"),
    ("hy_drain",  "HY_DRAIN (EWMA+Hyst)","#0ea5e9"),
    ("hy_ewma1t", "HY_EWMA1T (1-thresh)","#7c3aed"),
    ("hy_raw1t",  "HY_RAW1T (raw 1-thr)","#f59e0b"),
    ("nx_dyad05", "Noxim DYAD_G (OR)",   "#dc2626"),
]
SW_RHOS = {
    "uniform":    [0.05, 0.10, 0.20, 0.30, 0.40],
    "transpose":  [0.05, 0.10, 0.20, 0.30, 0.40],
    "complement": [0.05, 0.10, 0.20, 0.30],
    "hotspot":    [0.05, 0.10, 0.20],
}

fig, axes = plt.subplots(2, 2, figsize=(12.2, 8.4), sharey=False)
for ax, pat in zip(axes.flat, PATTERNS):
    rlist = SW_RHOS[pat]
    x = np.arange(len(rlist))
    w = 0.155
    offsets = np.linspace(-2*w, 2*w, len(SW_SYSTEMS))
    for off, (sname, label, col) in zip(offsets, SW_SYSTEMS):
        vals = [idx[(pat, r, sname)]["switches_mean"] for r in rlist]
        bars = ax.bar(x + off, vals, width=w, color=col, label=label, edgecolor="white", linewidth=0.5)
        # Annotate rho=0.30 (or 0.20 on hotspot) for HY_V6 vs DYAD_G
        target_rho = 0.20 if pat == "hotspot" else (0.20 if pat == "complement" else 0.30)
        if sname == "hy_v6" and target_rho in rlist:
            ti = rlist.index(target_rho)
            dy_val = idx[(pat, target_rho, "nx_dyad05")]["switches_mean"]
            v6_val = vals[ti]
            if v6_val > 0 and dy_val > 0:
                y_max = max(idx[(pat, r, s)]["switches_mean"] for r in rlist for s, _, _ in SW_SYSTEMS)
                y_txt = min(y_max * 1.07, max(v6_val + y_max * 0.28, y_max * 0.68))
                if pat == "hotspot":
                    y_txt = v6_val + y_max * 0.26
                ax.annotate(f"{dy_val/v6_val:.1f}× fewer\nvs DYAD",
                            xy=(x[ti] + off, v6_val),
                            xytext=(x[ti] + off, y_txt),
                            fontsize=7.3, fontweight="bold", color="#1e3a8a", ha="center", va="bottom",
                            bbox=dict(facecolor="white", edgecolor="#93c5fd", boxstyle="round,pad=0.22", alpha=0.95),
                            arrowprops=dict(arrowstyle="->", color="#1d4ed8", lw=1.0))
    ax.set_xticks(x)
    ax.set_xticklabels([f"ρ={r:.2f}" for r in rlist])
    ax.set_title(PAT_TITLES[pat])
    ax.set_ylabel("Global Mode Switches / 20k cyc")
    ax.set_ylim(0, max(idx[(pat, r, s)]["switches_mean"] for r in rlist for s, _, _ in SW_SYSTEMS) * 1.18)

handles, labels = axes[0, 0].get_legend_handles_labels()
fig.legend(handles, labels, loc="upper center", bbox_to_anchor=(0.5, 1.02), ncol=5, frameon=True, edgecolor="#cbd5e1")
fig.suptitle("Mode-Switching Instability (Ping-Pong) — HYSTERoC vs. Single-Threshold & Noxim DYAD 0.5", y=1.07, fontsize=13, fontweight="bold")
fig.text(0.5, -0.02,
         "Noxim DYAD_G counts flips of the global OR across all 16 routers' inCongestion() flags (analogous to HYSTERoC's global-max mode bit). "
         "Per-router DYAD flips (summed over 16 routers) are much higher (e.g. 10,981 at uniform ρ=0.30).",
         ha="center", fontsize=8.8, color="#475569", style="italic")
fig.tight_layout()
save_and_copy(fig, "fig3_switching_comparison.png")

# ---------------------------------------------------------------------------
# Fig 4: Peak Normalized Throughput Δ% vs Own XY Baseline
# ---------------------------------------------------------------------------
fig, ax = plt.subplots(figsize=(10.2, 5.2))
x = np.arange(len(PATTERNS))
groups = [
    ("hy_v6",     "hy_xy", "HYSTERoC v6 (no-drain)",  "#1d4ed8"),
    ("hy_drain",  "hy_xy", "HYSTERoC drain-and-sw",   "#0ea5e9"),
    ("nx_oe",     "nx_xy", "Noxim Odd-Even",          "#f59e0b"),
    ("nx_dyad05", "nx_xy", "Noxim DYAD 0.5",          "#dc2626"),
]
w = 0.19
offsets = np.linspace(-1.5*w, 1.5*w, len(groups))

def peak_norm(pat, sysname):
    return max(idx[(pat, r, sysname)]["thr_norm_mean"] for r in RHOS)

for off, (sname, base_name, label, col) in zip(offsets, groups):
    deltas = [100.0 * (peak_norm(p, sname) / peak_norm(p, base_name) - 1.0) for p in PATTERNS]
    bars = ax.bar(x + off, deltas, width=w, color=col, label=label, edgecolor="white", linewidth=0.6)
    for b, val in zip(bars, deltas):
        va = "bottom" if val >= 0 else "top"
        dy = 0.8 if val >= 0 else -0.8
        ax.text(b.get_x() + b.get_width()/2, val + dy, f"{val:+.1f}%",
                ha="center", va=va, fontsize=8.0, fontweight="bold", color="#1e293b")

ax.axhline(0, color="#334155", lw=1.0)
ax.set_xticks(x)
ax.set_xticklabels([PAT_TITLES[p] for p in PATTERNS])
ax.set_ylabel("Peak Normalized Throughput Change vs. Own XY (%)")
ax.set_ylim(-41, 36)
ax.set_title("Peak Throughput Gain / Loss Relative to Each Simulator's Own XY Baseline (ρ = 0.05..0.90)", pad=14)
ax.legend(loc="upper right", frameon=True, edgecolor="#cbd5e1", ncol=2)
fig.tight_layout()
save_and_copy(fig, "fig4_peak_gain_vs_xy.png")
