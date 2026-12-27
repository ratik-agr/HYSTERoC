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
VERILATOR_DIR = os.environ.get("VERILATOR_DIR", os.path.join(BENCH_DIR, "build"))
NOXIM = os.path.join(NOXIM_DIR, "bin/noxim")
NOXIM_CFG = os.path.join(NOXIM_DIR, "config_examples/default_configMeshNoHUB.yaml")
NOXIM_PWR = os.path.join(NOXIM_DIR, "bin/power.yaml")
TBL_TRANSPOSE = os.path.join(BENCH_DIR, "traffic/transpose_nodiag.txt")
TBL_COMPLEMENT = os.path.join(BENCH_DIR, "traffic/complement.txt")

WARMUP = 2000
MEASURE = 20000
SIM = WARMUP + MEASURE
SEEDS = [1, 2, 3]
# Normalized offered load rho = offered_flits_per_node_per_cycle / per_link_bw
# HYSTERoC link_bw = 1.0 flit/cycle -> offered = rho, rate = round(rho * 65536 / 4)
# Noxim ABP link_bw = 0.5 flit/cycle -> offered = 0.5*rho, pir = 0.125*rho
RHOS = [0.05, 0.10, 0.20, 0.30, 0.40, 0.50, 0.60, 0.70, 0.80, 0.90]
PATTERNS = [
    ("uniform", 0),
    ("transpose", 2),
    ("complement", 3),
    ("hotspot", 1),
]

HY_MODELS = {
    "hy_xy": os.path.join(VERILATOR_DIR, "v_hy_xy/Vhy_wrap"),
    "hy_v6": os.path.join(VERILATOR_DIR, "v_hy_v6/Vhy_wrap"),
    "hy_drain": os.path.join(VERILATOR_DIR, "v_hy_drain/Vhy_wrap"),
    "hy_raw1t": os.path.join(VERILATOR_DIR, "v_hy_raw1t/Vhy_wrap"),
    "hy_ewma1t": os.path.join(VERILATOR_DIR, "v_hy_ewma1t/Vhy_wrap"),
}

NOXIM_MODELS = {
    "nx_xy": ["-routing", "XY", "-sel", "BUFFER_LEVEL"],
    "nx_oe": ["-routing", "ODD_EVEN", "-sel", "BUFFER_LEVEL"],
    "nx_dyad05": ["-routing", "DYAD", "0.5", "-sel", "BUFFER_LEVEL"],
}

def run_hy(name, binary, pat_name, pat_id, rho, seed):
    # Note: compiled HY models use SEED=1 by default; for seed 1 we run them once
    # (deterministic RTL PRNG); multi-seed is handled in Noxim and checked separately
    if seed != 1:
        return None
    rate = round(rho * 65536.0 / 4.0)
    offered = 4.0 * rate / 65536.0
    cmd = [binary, "--rate", str(rate), "--pat", str(pat_id),
           "--hotnode", "5", "--hotpct", "64",
           "--warmup", str(WARMUP), "--measure", str(MEASURE)]
    out = subprocess.check_output(cmd, text=True).strip()
    d = json.loads(out)
    return {
        "system": name, "family": "HYSTERoC", "pattern": pat_name,
        "rho": rho, "offered_fpc": round(offered, 5), "link_bw": 1.0,
        "seed": seed,
        "thr_ip": d["thr_ip"],
        "thr_norm": d["thr_ip"] / 1.0,
        "avg_lat": d["avg_lat_tot"],
        "avg_lat_net": d["avg_lat_net"],
        "max_lat": d["max_lat_tot"],
        "pkts": d["pkts"],
        "switches": d["switches"],
        "pp50": d["pp50"],
        "pp100": d["pp100"],
        "router_flips": "",
        "blocked": d["blocked"],
        "adapt_frac": d["adapt_cyc"] / MEASURE,
        "dropped": d["dropped"],
        "errors": d["bad"] + d["proto_err"] + d["alloc_err"] + d["drain_to"],
        "stall_max": d["stall_max"],
        "energy_j": "",
    }

def run_nx(name, extra_args, pat_name, rho, seed):
    offered = 0.5 * rho
    pir = offered / 4.0
    cmd = [NOXIM, "-config", NOXIM_CFG, "-power", NOXIM_PWR,
           "-dimx", "4", "-dimy", "4", "-buffer", "4", "-size", "4", "4",
           "-warmup", str(WARMUP), "-sim", str(SIM), "-seed", str(seed),
           "-pir", f"{pir:.6f}", "poisson"] + extra_args
    if pat_name == "uniform":
        cmd += ["-traffic", "random"]
    elif pat_name == "transpose":
        cmd += ["-traffic", "table", TBL_TRANSPOSE]
    elif pat_name == "complement":
        cmd += ["-traffic", "table", TBL_COMPLEMENT]
    elif pat_name == "hotspot":
        cmd += ["-traffic", "hotspot", "-hs", "5", "0.25"]
    out = subprocess.check_output(cmd, text=True, stderr=subprocess.STDOUT)
    def grab(pat, default=0.0):
        m = re.search(pat, out)
        return float(m.group(1)) if m else default
    thr_ip = grab(r"Average IP throughput \(flits/cycle/IP\): ([0-9.eE+-]+)")
    avg_lat = grab(r"Global average delay \(cycles\): ([0-9.eE+-]+)")
    max_lat = grab(r"Max delay \(cycles\): ([0-9.eE+-]+)")
    pkts = int(grab(r"Total received packets: ([0-9]+)"))
    energy = grab(r"Total energy \(J\): ([0-9.eE+-]+)")
    r_flips = int(grab(r"SW router_flips: ([0-9]+)"))
    r_pp50 = int(grab(r"SW router_pp50: ([0-9]+)"))
    r_pp100 = int(grab(r"SW router_pp100: ([0-9]+)"))
    g_flips = int(grab(r"SW global_flips: ([0-9]+)"))
    g_pp50 = int(grab(r"SW global_pp50: ([0-9]+)"))
    g_pp100 = int(grab(r"SW global_pp100: ([0-9]+)"))
    g_adapt = int(grab(r"SW global_adapt_cyc: ([0-9]+)"))
    return {
        "system": name, "family": "Noxim", "pattern": pat_name,
        "rho": rho, "offered_fpc": round(offered, 5), "link_bw": 0.5,
        "seed": seed,
        "thr_ip": thr_ip,
        "thr_norm": thr_ip / 0.5,
        "avg_lat": avg_lat,
        "avg_lat_net": "",
        "max_lat": int(max_lat),
        "pkts": pkts,
        "switches": g_flips if name == "nx_dyad05" else 0,
        "pp50": g_pp50 if name == "nx_dyad05" else 0,
        "pp100": g_pp100 if name == "nx_dyad05" else 0,
        "router_flips": r_flips if name == "nx_dyad05" else 0,
        "blocked": 0,
        "adapt_frac": (g_adapt / MEASURE) if name == "nx_dyad05" else (1.0 if name == "nx_oe" else 0.0),
        "dropped": 0,
        "errors": 0,
        "stall_max": "",
        "energy_j": energy,
    }

def main():
    jobs = []
    with ThreadPoolExecutor(max_workers=10) as ex:
        for pat_name, pat_id in PATTERNS:
            for rho in RHOS:
                for name, binary in HY_MODELS.items():
                    jobs.append(ex.submit(run_hy, name, binary, pat_name, pat_id, rho, 1))
                for name, args in NOXIM_MODELS.items():
                    for seed in SEEDS:
                        jobs.append(ex.submit(run_nx, name, args, pat_name, rho, seed))
        rows = []
        for f in as_completed(jobs):
            r = f.result()
            if r is not None:
                rows.append(r)

    rows.sort(key=lambda r: (r["pattern"], r["rho"], r["system"], r["seed"]))
    csv_path = os.path.join(BENCH_DIR, "results/cross_sim_raw.csv")
    fields = list(rows[0].keys())
    with open(csv_path, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)
    print(f"Wrote {len(rows)} rows to {csv_path}")

    # Also build exact equal-absolute-offered-load table for offered = 0.10, 0.20, 0.30, 0.40
    # (for Noxim, offered=0.20 => rho=0.40, offered=0.30 => rho=0.60, offered=0.40 => rho=0.80)
    # Already present in our grid! Check rho values: 0.05..0.90 gives offered = 0.05..0.45 for Noxim.
    summary = {}
    for r in rows:
        key = (r["pattern"], r["rho"], r["system"])
        summary.setdefault(key, []).append(r)
    sum_path = os.path.join(BENCH_DIR, "results/cross_sim_summary.json")
    out = []
    for (pat, rho, sysname), items in sorted(summary.items()):
        out.append({
            "pattern": pat, "rho": rho, "system": sysname,
            "family": items[0]["family"], "offered_fpc": items[0]["offered_fpc"],
            "n_seeds": len(items),
            "thr_ip_mean": mean(x["thr_ip"] for x in items),
            "thr_norm_mean": mean(x["thr_norm"] for x in items),
            "avg_lat_mean": mean(x["avg_lat"] for x in items),
            "avg_lat_sd": stdev(x["avg_lat"] for x in items) if len(items) > 1 else 0.0,
            "switches_mean": mean(x["switches"] for x in items),
            "pp50_mean": mean(x["pp50"] for x in items),
            "pp100_mean": mean(x["pp100"] for x in items),
            "router_flips_mean": mean(x["router_flips"] for x in items if x["router_flips"] != "") if items[0]["family"] == "Noxim" else 0.0,
            "blocked_mean": mean(x["blocked"] for x in items),
            "adapt_frac_mean": mean(x["adapt_frac"] for x in items),
            "dropped_max": max(x["dropped"] for x in items),
            "errors_sum": sum(x["errors"] for x in items),
        })
    with open(sum_path, "w") as f:
        json.dump(out, f, indent=2)
    print(f"Wrote {len(out)} summary rows to {sum_path}")

if __name__ == "__main__":
    main()
