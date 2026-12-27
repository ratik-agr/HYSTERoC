#!/usr/bin/env python3
"""
Exact constant-mean 2-state Markov-modulated (ON/OFF Gilbert-Elliott) bursty
traffic sweep in patched Noxim (strictly HYSTERoC v6 vs baselines).

Uses Noxim's `-pir R custom Q` mode where:
  R = P(OFF -> ON), Q = P(ON -> ON)
  Mean burst length L_ON = 1 / (1 - Q)  [packets]
  Steady-state mean packet rate pi = R / (1 - Q + R)
  Solving for constant mean pi at given L_ON:
    Q = 1 - 1 / L_ON
    R = pi * (1 - Q) / (1 - pi)
For Poisson baseline (L_ON = 1), Q = R = pi.
"""
import csv
import json
import os
import re
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from statistics import mean, stdev

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BURSTY_DIR = os.path.dirname(SCRIPT_DIR)
NOXIM_BENCH_DIR = os.path.dirname(BURSTY_DIR)
NOXIM_DIR = os.environ.get("NOXIM_DIR", os.path.join(NOXIM_BENCH_DIR, "noxim"))

NOXIM_BIN = os.environ.get("NOXIM_BIN", os.path.join(NOXIM_DIR, "bin/noxim"))
NOXIM_CFG = os.environ.get("NOXIM_CFG", os.path.join(NOXIM_DIR, "config_examples/default_configMeshNoHUB.yaml"))
NOXIM_PWR = os.environ.get("NOXIM_PWR", os.path.join(NOXIM_DIR, "bin/power.yaml"))
TBL_TRANSPOSE = os.path.join(NOXIM_BENCH_DIR, "traffic/transpose_nodiag.txt")
TBL_COMPLEMENT = os.path.join(NOXIM_BENCH_DIR, "traffic/complement.txt")

WARMUP = 2000
MEASURE = 20000
SIM = WARMUP + MEASURE
SEEDS = [1, 2, 3]
RHOS = [0.10, 0.30, 0.50]            # offered = 0.5 * rho f/n/c; pi = offered / 4
BURST_LENS = [1, 2, 5, 10]           # packets per burst (1 = Poisson baseline)
PATTERNS = ["uniform", "transpose", "complement", "hotspot"]

ALGS = [
    ("XY",              ["-routing", "XY", "-sel", "BUFFER_LEVEL"]),
    ("ODD_EVEN",        ["-routing", "ODD_EVEN", "-sel", "BUFFER_LEVEL"]),
    ("DYAD_05",         ["-routing", "DYAD", "0.5", "-sel", "BUFFER_LEVEL"]),
    ("HYSTEROC_RAW1T",  ["-routing", "HYSTEROC_RAW1T", "-sel", "BUFFER_LEVEL"]),
    ("HYSTEROC_EWMA1T", ["-routing", "HYSTEROC_EWMA1T", "-sel", "BUFFER_LEVEL"]),
    ("HYSTEROC_V6",     ["-routing", "HYSTEROC_V6", "-sel", "BUFFER_LEVEL"]),
]

def markov_params(pi, l_on):
    if l_on == 1:
        return pi, pi
    q = 1.0 - (1.0 / l_on)
    r = pi * (1.0 - q) / (1.0 - pi)
    return r, q

def write_markov_table(base_path, out_path, r_prob, q_prob):
    """Write a 4-column Noxim traffic table (src dst pir por).

    Noxim's GlobalTrafficTable::load() ignores global `-pir ... custom Q` for
    table-based traffic and defaults `por = pir` unless column 4 is given.
    """
    lines = []
    with open(base_path) as f:
        for line in f:
            s = line.strip()
            if not s or s.startswith("%"):
                continue
            parts = s.split()
            if len(parts) >= 2:
                lines.append(f"{parts[0]} {parts[1]} {r_prob:.8f} {q_prob:.8f}")
    with open(out_path, "w") as f:
        f.write(f"% Markov ON/OFF table: pir=R={r_prob:.8f}, por=Q={q_prob:.8f}\n")
        f.write("\n".join(lines) + "\n")

def run_one(alg_name, extra_args, pat, rho, l_on, seed, table_path=None):
    offered = 0.5 * rho
    pi = offered / 4.0
    r_prob, q_prob = markov_params(pi, l_on)
    pir_args = ["-pir", f"{pi:.8f}", "poisson"] if l_on == 1 else ["-pir", f"{r_prob:.8f}", "custom", f"{q_prob:.8f}"]
    cmd = [NOXIM_BIN, "-config", NOXIM_CFG, "-power", NOXIM_PWR,
           "-dimx", "4", "-dimy", "4", "-buffer", "4", "-size", "4", "4",
           "-warmup", str(WARMUP), "-sim", str(SIM), "-seed", str(seed)] + pir_args + extra_args
    if pat == "uniform":
        cmd += ["-traffic", "random"]
    elif pat in ("transpose", "complement"):
        cmd += ["-traffic", "table", table_path]
    elif pat == "hotspot":
        cmd += ["-traffic", "hotspot", "-hs", "5", "0.25"]

    out = subprocess.check_output(cmd, text=True, stderr=subprocess.STDOUT)
    def grab(p, default=0.0):
        m = re.search(p, out)
        return float(m.group(1)) if m else default

    thr_ip = grab(r"Average IP throughput \(flits/cycle/IP\): ([0-9.eE+-]+)")
    return {
        "alg": alg_name, "pattern": pat, "rho": rho, "offered_fpc": round(offered, 5),
        "burst_pkts": l_on, "burst_flits": l_on * 4,
        "markov_r": round(r_prob, 6), "markov_q": round(q_prob, 6),
        "seed": seed,
        "thr_ip": thr_ip, "thr_norm": thr_ip / 0.5,
        "avg_lat": grab(r"Global average delay \(cycles\): ([0-9.eE+-]+)"),
        "max_lat": grab(r"Max delay \(cycles\): ([0-9.eE+-]+)"),
        "pkts": int(grab(r"Total received packets: ([0-9]+)")),
        "global_flips": int(grab(r"SW global_flips: ([0-9]+)")),
        "global_pp50": int(grab(r"SW global_pp50: ([0-9]+)")),
        "global_pp100": int(grab(r"SW global_pp100: ([0-9]+)")),
        "router_flips": int(grab(r"SW router_flips: ([0-9]+)")),
        "adapt_frac": grab(r"SW global_adapt_cyc: ([0-9]+)") / MEASURE,
    }

def main():
    res_dir = os.path.join(BURSTY_DIR, "results")
    os.makedirs(res_dir, exist_ok=True)
    jobs = []
    with tempfile.TemporaryDirectory(prefix="noxim_bursty_tbl_") as tmp_dir:
        tables = {}
        for rho in RHOS:
            pi = (0.5 * rho) / 4.0
            for l_on in BURST_LENS:
                r_prob, q_prob = markov_params(pi, l_on)
                for pat, base in (("transpose", TBL_TRANSPOSE), ("complement", TBL_COMPLEMENT)):
                    tpath = os.path.join(tmp_dir, f"{pat}_r{rho:.2f}_L{l_on}.txt")
                    write_markov_table(base, tpath, r_prob, q_prob)
                    tables[(pat, rho, l_on)] = tpath
        with ThreadPoolExecutor(max_workers=10) as ex:
            for pat in PATTERNS:
                for rho in RHOS:
                    for l_on in BURST_LENS:
                        tpath = tables.get((pat, rho, l_on))
                        for alg_name, args in ALGS:
                            for seed in SEEDS:
                                jobs.append(ex.submit(run_one, alg_name, args, pat, rho, l_on, seed, tpath))
            rows = [f.result() for f in as_completed(jobs)]

    rows.sort(key=lambda r: (r["pattern"], r["rho"], r["burst_pkts"], r["alg"], r["seed"]))
    raw_path = os.path.join(res_dir, "bursty_raw.csv")
    with open(raw_path, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)

    grp = {}
    for r in rows:
        grp.setdefault((r["pattern"], r["rho"], r["burst_pkts"], r["alg"]), []).append(r)

    summary = []
    for (pat, rho, l_on, alg), items in sorted(grp.items()):
        summary.append({
            "pattern": pat, "rho": rho, "offered_fpc": items[0]["offered_fpc"],
            "burst_pkts": l_on, "burst_flits": l_on * 4, "alg": alg, "n_seeds": len(items),
            "markov_r": items[0]["markov_r"], "markov_q": items[0]["markov_q"],
            "thr_ip_mean": round(mean(x["thr_ip"] for x in items), 6),
            "thr_norm_mean": round(mean(x["thr_norm"] for x in items), 6),
            "avg_lat_mean": round(mean(x["avg_lat"] for x in items), 3),
            "avg_lat_sd": round(stdev(x["avg_lat"] for x in items), 3) if len(items) > 1 else 0.0,
            "max_lat_mean": round(mean(x["max_lat"] for x in items), 1),
            "flips_mean": round(mean(x["global_flips"] for x in items), 2),
            "flips_sd": round(stdev(x["global_flips"] for x in items), 2) if len(items) > 1 else 0.0,
            "pp50_mean": round(mean(x["global_pp50"] for x in items), 2),
            "pp100_mean": round(mean(x["global_pp100"] for x in items), 2),
            "router_flips_mean": round(mean(x["router_flips"] for x in items), 2),
            "adapt_frac_mean": round(mean(x["adapt_frac"] for x in items), 4),
        })

    sum_path = os.path.join(res_dir, "bursty_summary.json")
    with open(sum_path, "w") as f:
        json.dump(summary, f, indent=2)
    print(f"Wrote {len(rows)} raw rows and {len(summary)} summary rows.")

if __name__ == "__main__":
    main()
