#!/usr/bin/env python3
import csv
import json
import os
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor, as_completed
from statistics import mean, stdev

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BENCH_DIR = os.path.dirname(SCRIPT_DIR)
NOXIM_DIR = os.environ.get("NOXIM_DIR", os.path.join(BENCH_DIR, "noxim"))
NOXIM = os.path.join(NOXIM_DIR, "bin/noxim")
NOXIM_CFG = os.path.join(NOXIM_DIR, "config_examples/default_configMeshNoHUB.yaml")
NOXIM_PWR = os.path.join(NOXIM_DIR, "bin/power.yaml")
TBL_TRANSPOSE = os.path.join(BENCH_DIR, "traffic/transpose_nodiag.txt")
TBL_COMPLEMENT = os.path.join(BENCH_DIR, "traffic/complement.txt")

WARMUP = 2000
MEASURE = 20000
SIM = WARMUP + MEASURE
SEEDS = [1, 2, 3]
RHOS = [0.05, 0.10, 0.20, 0.30, 0.40, 0.50, 0.60, 0.70, 0.80, 0.90]
PATTERNS = ["uniform", "transpose", "complement", "hotspot"]

ALGS = [
    ("XY",              ["-routing", "XY", "-sel", "BUFFER_LEVEL"]),
    ("ODD_EVEN",        ["-routing", "ODD_EVEN", "-sel", "BUFFER_LEVEL"]),
    ("DYAD_05",         ["-routing", "DYAD", "0.5", "-sel", "BUFFER_LEVEL"]),
    ("HYSTEROC_BASE",   ["-routing", "HYSTEROC_BASE", "-sel", "BUFFER_LEVEL"]),
    ("HYSTEROC_RAW1T",  ["-routing", "HYSTEROC_RAW1T", "-sel", "BUFFER_LEVEL"]),
    ("HYSTEROC_EWMA1T", ["-routing", "HYSTEROC_EWMA1T", "-sel", "BUFFER_LEVEL"]),
    ("HYSTEROC_V6",     ["-routing", "HYSTEROC_V6", "-sel", "BUFFER_LEVEL"]),
]

def run_one(alg_name, extra_args, pat, rho, seed):
    offered = 0.5 * rho
    pir = offered / 4.0
    cmd = [NOXIM, "-config", NOXIM_CFG, "-power", NOXIM_PWR,
           "-dimx", "4", "-dimy", "4", "-buffer", "4", "-size", "4", "4",
           "-warmup", str(WARMUP), "-sim", str(SIM), "-seed", str(seed),
           "-pir", f"{pir:.6f}", "poisson"] + extra_args
    if pat == "uniform":
        cmd += ["-traffic", "random"]
    elif pat == "transpose":
        cmd += ["-traffic", "table", TBL_TRANSPOSE]
    elif pat == "complement":
        cmd += ["-traffic", "table", TBL_COMPLEMENT]
    elif pat == "hotspot":
        cmd += ["-traffic", "hotspot", "-hs", "5", "0.25"]

    out = subprocess.check_output(cmd, text=True, stderr=subprocess.STDOUT)
    def grab(p, default=0.0):
        m = re.search(p, out)
        return float(m.group(1)) if m else default

    thr_ip = grab(r"Average IP throughput \(flits/cycle/IP\): ([0-9.eE+-]+)")
    return {
        "alg": alg_name, "pattern": pat, "rho": rho, "pir": round(pir, 6),
        "offered_fpc": round(offered, 5), "seed": seed,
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
    jobs = []
    with ThreadPoolExecutor(max_workers=10) as ex:
        for pat in PATTERNS:
            for rho in RHOS:
                for alg_name, args in ALGS:
                    for seed in SEEDS:
                        jobs.append(ex.submit(run_one, alg_name, args, pat, rho, seed))
        rows = [f.result() for f in as_completed(jobs)]

    rows.sort(key=lambda r: (r["pattern"], r["rho"], r["alg"], r["seed"]))
    raw_path = os.path.join(BENCH_DIR, "results/noxim_only_raw.csv")
    with open(raw_path, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)

    grp = {}
    for r in rows:
        grp.setdefault((r["pattern"], r["rho"], r["alg"]), []).append(r)

    summary = []
    for (pat, rho, alg), items in sorted(grp.items()):
        summary.append({
            "pattern": pat, "rho": rho, "alg": alg, "n_seeds": len(items),
            "pir": items[0]["pir"], "offered_fpc": items[0]["offered_fpc"],
            "thr_ip_mean": mean(x["thr_ip"] for x in items),
            "thr_norm_mean": mean(x["thr_norm"] for x in items),
            "avg_lat_mean": mean(x["avg_lat"] for x in items),
            "avg_lat_sd": stdev(x["avg_lat"] for x in items) if len(items) > 1 else 0.0,
            "max_lat_mean": mean(x["max_lat"] for x in items),
            "flips_mean": mean(x["global_flips"] for x in items),
            "flips_sd": stdev(x["global_flips"] for x in items) if len(items) > 1 else 0.0,
            "pp50_mean": mean(x["global_pp50"] for x in items),
            "router_flips_mean": mean(x["router_flips"] for x in items),
            "adapt_frac_mean": mean(x["adapt_frac"] for x in items),
        })

    sum_path = os.path.join(BENCH_DIR, "results/noxim_only_summary.json")
    with open(sum_path, "w") as f:
        json.dump(summary, f, indent=2)
    print(f"Wrote {len(rows)} raw rows and {len(summary)} summary rows.")

if __name__ == "__main__":
    main()
