#!/usr/bin/env python3
"""Capture a cycle-by-cycle congestion & mode trace from HYSTERoC v6 RTL via
Icarus Verilog and compare single-threshold (T=128) vs. dual-threshold
hysteresis (TLOW=96, THIGH=160) on the exact same congestion sequence.
"""

import argparse
import csv
import os
import subprocess
import tempfile

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BENCH_DIR = os.path.dirname(SCRIPT_DIR)
REPO_ROOT = os.path.dirname(os.path.dirname(BENCH_DIR))

DEFAULT_CSV = os.path.join(BENCH_DIR, "results", "hysteresis_trace_uniform_r020.csv")
DEFAULT_PNG = os.path.join(BENCH_DIR, "plots", "hysteresis_trace_uniform_r020.png")

THRESH_SINGLE = 128
TLOW = 96
THIGH = 160


def mode_stats(cycles, modes):
    flips = 0
    pp50 = 0
    pp100 = 0
    last_flip = None
    for i in range(1, len(modes)):
        if modes[i] != modes[i - 1]:
            flips += 1
            if last_flip is not None:
                dt = cycles[i] - last_flip
                if dt <= 50:
                    pp50 += 1
                if dt <= 100:
                    pp100 += 1
            last_flip = cycles[i]
    adapt_frac = sum(modes) / len(modes) if modes else 0.0
    return {"flips": flips, "pp50": pp50, "pp100": pp100, "adapt_frac": adapt_frac}


def compile_and_run(rate, pat, warmup, end):
    with tempfile.TemporaryDirectory() as tmpdir:
        sim_out = os.path.join(tmpdir, "tb_trace_dump.vvp")
        cmd_build = [
            "iverilog", "-g2001", "-o", sim_out,
            "-I", os.path.join(REPO_ROOT, "rtl", "common"),
            "-f", os.path.join(REPO_ROOT, "sim", "hysteroc.f"),
            "-f", os.path.join(REPO_ROOT, "sim", "hysteroc_bench.f"),
            os.path.join(BENCH_DIR, "rtl_harness", "hy_wrap.v"),
            os.path.join(BENCH_DIR, "rtl_harness", "tb_trace_dump.v"),
        ]
        subprocess.run(cmd_build, cwd=REPO_ROOT, check=True)
        cmd_run = [
            "vvp", sim_out,
            f"+RATE={rate}",
            f"+PAT={pat}",
            f"+WARMUP={warmup}",
            f"+END={end}",
        ]
        res = subprocess.run(cmd_run, cwd=REPO_ROOT, capture_output=True, text=True, check=True)

    rows = []
    for line in res.stdout.splitlines():
        line = line.strip()
        if not line or line.startswith("cycle,"):
            continue
        parts = line.split(",")
        if len(parts) != 4:
            continue
        try:
            cyc, raw_max, ewma_max, hyst_dual = (int(p) for p in parts)
        except ValueError:
            continue
        single_raw = 1 if raw_max >= THRESH_SINGLE else 0
        single_ewma = 1 if ewma_max >= THRESH_SINGLE else 0
        rows.append({
            "cycle": cyc,
            "raw_max": raw_max,
            "ewma_max": ewma_max,
            "single_raw_mode": single_raw,
            "single_ewma_mode": single_ewma,
            "hyst_dual_mode": hyst_dual,
        })
    return rows


def write_csv(rows, out_csv):
    os.makedirs(os.path.dirname(out_csv), exist_ok=True)
    fieldnames = [
        "cycle", "raw_max", "ewma_max",
        "single_raw_mode", "single_ewma_mode", "hyst_dual_mode",
    ]
    with open(out_csv, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def make_plot(rows, out_png, label):
    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    cyc = [r["cycle"] for r in rows]
    raw = [r["raw_max"] for r in rows]
    ewma = [r["ewma_max"] for r in rows]
    s_raw = [r["single_raw_mode"] for r in rows]
    s_ewma = [r["single_ewma_mode"] for r in rows]
    hyst = [r["hyst_dual_mode"] for r in rows]

    st_raw = mode_stats(cyc, s_raw)
    st_ewma = mode_stats(cyc, s_ewma)
    st_hyst = mode_stats(cyc, hyst)

    fig, axes = plt.subplots(
        4, 1, figsize=(11, 7.6), sharex=True,
        gridspec_kw={"height_ratios": [2.2, 1.0, 1.0, 1.0]},
    )

    ax0 = axes[0]
    ax0.axhspan(TLOW, THIGH, color="#fde68a", alpha=0.35, label=f"Hysteresis band ({TLOW}–{THIGH})")
    ax0.plot(cyc, raw, color="#94a3b8", linewidth=0.9, alpha=0.85, label="raw_max")
    ax0.plot(cyc, ewma, color="#1d4ed8", linewidth=1.6, label="ewma_max (α = 1/8)")
    ax0.axhline(THIGH, color="#dc2626", linestyle="--", linewidth=0.9, label=f"THIGH = {THIGH}")
    ax0.axhline(THRESH_SINGLE, color="#475569", linestyle=":", linewidth=0.9, label=f"T_single = {THRESH_SINGLE}")
    ax0.axhline(TLOW, color="#059669", linestyle="--", linewidth=0.9, label=f"TLOW = {TLOW}")
    ax0.set_ylim(-5, 265)
    ax0.set_ylabel("Congestion\n(0–255)")
    ax0.set_title(f"Single-Threshold vs. Dual-Threshold Hysteresis on Identical Trace ({label})")
    ax0.legend(loc="upper right", ncol=3, fontsize=8, frameon=True)
    ax0.grid(True, alpha=0.25)

    panels = [
        (axes[1], s_raw, "#dc2626",
         f"Single-Threshold on Raw (T={THRESH_SINGLE})\n{st_raw['flips']} switches (pp50={st_raw['pp50']})"),
        (axes[2], s_ewma, "#d97706",
         f"Single-Threshold on EWMA (T={THRESH_SINGLE})\n{st_ewma['flips']} switches (pp50={st_ewma['pp50']})"),
        (axes[3], hyst, "#059669",
         f"HYSTERoC v6 Dual-Threshold ({TLOW}/{THIGH})\n{st_hyst['flips']} switches (pp50={st_hyst['pp50']})"),
    ]
    for ax, series, color, text in panels:
        ax.step(cyc, series, where="post", color=color, linewidth=1.35)
        ax.fill_between(cyc, 0, series, step="post", color=color, alpha=0.18)
        ax.set_ylim(-0.15, 1.3)
        ax.set_yticks([0, 1])
        ax.set_yticklabels(["Det", "Adapt"], fontsize=8)
        ax.grid(True, alpha=0.25)
        ax.text(
            0.01, 0.86, text, transform=ax.transAxes,
            va="top", ha="left", fontsize=8.5, fontweight="bold",
            bbox=dict(boxstyle="round,pad=0.2", facecolor="white", alpha=0.85, edgecolor="none"),
        )

    axes[3].set_xlabel("Cycle offset after warm-up (cycles 2000–2600)")
    axes[3].set_xlim(cyc[0], cyc[-1])
    fig.tight_layout()
    fig.savefig(out_png, dpi=160)
    plt.close(fig)
    return st_raw, st_ewma, st_hyst


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--rate", type=int, default=3277, help="TG rate (3277 ≈ rho 0.20)")
    ap.add_argument("--pat", type=int, default=0, help="Traffic pattern (0=Uniform, 2=Transpose, 3=Complement)")
    ap.add_argument("--warmup", type=int, default=2000)
    ap.add_argument("--end", type=int, default=2600)
    ap.add_argument("--csv", default=DEFAULT_CSV)
    ap.add_argument("--png", default=DEFAULT_PNG)
    ap.add_argument("--label", default="HYSTERoC v6 RTL, Uniform ρ = 0.20, seed = 1")
    args = ap.parse_args()

    rows = compile_and_run(args.rate, args.pat, args.warmup, args.end)
    if not rows:
        raise RuntimeError("No trace rows captured from simulation.")
    write_csv(rows, args.csv)
    st_raw, st_ewma, st_hyst = make_plot(rows, args.png, args.label)

    print(f"Wrote {len(rows)} rows -> {args.csv}")
    print(f"Wrote plot -> {args.png}")
    print(f"single_raw_mode  : switches={st_raw['flips']:3d}  pp50={st_raw['pp50']:3d}  pp100={st_raw['pp100']:3d}  adapt_frac={st_raw['adapt_frac']:.3f}")
    print(f"single_ewma_mode : switches={st_ewma['flips']:3d}  pp50={st_ewma['pp50']:3d}  pp100={st_ewma['pp100']:3d}  adapt_frac={st_ewma['adapt_frac']:.3f}")
    print(f"hyst_dual_mode   : switches={st_hyst['flips']:3d}  pp50={st_hyst['pp50']:3d}  pp100={st_hyst['pp100']:3d}  adapt_frac={st_hyst['adapt_frac']:.3f}")


if __name__ == "__main__":
    main()
