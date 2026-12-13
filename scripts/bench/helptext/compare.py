# Copyright (C) 2026 Germán Luis Aracil Boned
# SPDX-License-Identifier: GPL-3.0-or-later
"""Time a fresh process emitting the short help to a pipe. Durations are ns."""
import argparse
import csv
from itertools import permutations
import os
from pathlib import Path
import statistics
import subprocess
import sys
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="directory with pas, go and rust")
    parser.add_argument("--compiler", default="paslangc")
    parser.add_argument("--cpu", type=int, required=True)
    parser.add_argument("--rounds", type=int, default=300)
    args = parser.parse_args()
    if args.cpu not in os.sched_getaffinity(0) or args.rounds < 6 or args.rounds % 6:
        parser.error("select an available CPU and a positive multiple of six rounds")
    os.sched_setaffinity(0, {args.cpu})
    env = dict(os.environ, GOMAXPROCS="1", PASLANG_MAXPROCS="1")
    help_text = subprocess.check_output([args.compiler, "-h"], env=env)
    if b'Report bugs to:' not in help_text or not help_text.endswith(b'\n'):
        raise ValueError("use a compiler with the support address in its short help")
    commands = {name: [args.directory.resolve() / name, help_text]
                for name in ("pas", "go", "rust")}
    orders = list(permutations(commands))
    samples = []
    writer = csv.DictWriter(sys.stdout, fieldnames=list(commands), lineterminator="\n")
    writer.writeheader()
    for i in range(-6, args.rounds):
        row = {}
        for name in orders[i % len(orders)]:
            start = time.perf_counter_ns()
            result = subprocess.run(commands[name], capture_output=True, env=env, check=True)
            row[name] = time.perf_counter_ns() - start
            if result.stdout != help_text or result.stderr:
                raise ValueError(f"{name} produced unexpected output")
        if i >= 0:
            samples.append(row)
            writer.writerow(row)
    print(len(help_text), "bytes per invocation", file=sys.stderr)
    for name in commands:
        times = [s[name] / 1000 for s in samples]
        q = statistics.quantiles(times, method="inclusive")
        print(name, "Q1, median, Q3 (us)", *q, file=sys.stderr)


if __name__ == "__main__":
    main()
