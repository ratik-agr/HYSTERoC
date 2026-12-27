#!/usr/bin/env python3
"""
read_uart.py : Read and decode HYSTERoC telemetry lines from Arty A7 USB-UART.

Usage:
  python3 read_uart.py --port /dev/ttyUSB1 --baud 115200 --measure 40000
"""

import argparse
import re
import sys

PATTERNS = {0: "uniform", 1: "hotspot", 2: "transpose", 3: "complement", 4: "neighbour"}
LOADS = {0: 0.20, 1: 0.30, 2: 0.45, 3: 0.60}

LINE_RE = re.compile(
    r"HY6 P=([0-9A-Fa-f]) L=([0-9A-Fa-f]) PKT=([0-9A-Fa-f]{8}) EJ=([0-9A-Fa-f]{8}) "
    r"LT=([0-9A-Fa-f]{8}) LN=([0-9A-Fa-f]{8}) SW=([0-9A-Fa-f]{8}) PP=([0-9A-Fa-f]{8}) "
    r"BK=([0-9A-Fa-f]{8}) DR=([0-9A-Fa-f]{8}) E=([01])"
)


def decode_line(line, measure):
    m = LINE_RE.search(line)
    if not m:
        return None
    p = int(m.group(1), 16)
    l = int(m.group(2), 16)
    pkts = int(m.group(3), 16)
    ej = int(m.group(4), 16)
    lt = int(m.group(5), 16)
    ln = int(m.group(6), 16)
    sw = int(m.group(7), 16)
    pp = int(m.group(8), 16)
    bk = int(m.group(9), 16)
    dr = int(m.group(10), 16)
    err = int(m.group(11))

    tput = ej / (16.0 * measure)
    mean_lt = (lt / pkts) if pkts else 0.0
    mean_ln = (ln / pkts) if pkts else 0.0
    return (
        f"pat={PATTERNS.get(p, p):<10} load={LOADS.get(l, l):.2f} | "
        f"tput={tput:.3f} pkts={pkts} tot_lat={mean_lt:.2f} net_lat={mean_ln:.2f} | "
        f"sw={sw} pp50={pp} blk={bk} drop={dr} err={err}"
    )


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", default="/dev/ttyUSB1")
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--measure", type=int, default=40000)
    args = ap.parse_args()

    try:
        import serial
    except ImportError:
        print("Install pyserial (`pip install pyserial`) or run `screen /dev/ttyUSB1 115200`.", file=sys.stderr)
        sys.exit(1)

    with serial.Serial(args.port, args.baud, timeout=1.0) as ser:
        print(f"Listening on {args.port} at {args.baud} baud (press BTN0 on Arty A7 to trigger)...")
        while True:
            raw = ser.readline().decode("ascii", errors="replace").strip()
            if not raw:
                continue
            decoded = decode_line(raw, args.measure)
            print(decoded if decoded else raw)


if __name__ == "__main__":
    main()
