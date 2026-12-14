# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare whole-process times for the two-waiter example. CSV values are ns."""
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
    parser.add_argument("directory", type=Path, help="directory containing pas, go and rust")
    parser.add_argument("--cpu", type=int, required=True)
    parser.add_argument("--rounds", type=int, default=300)
    args = parser.parse_args()
    if args.cpu not in os.sched_getaffinity(0) or args.rounds < 6 or args.rounds % 6:
        parser.error("select an available CPU and a positive multiple of six rounds")

    os.sched_setaffinity(0, {args.cpu})
    env = dict(os.environ, GOMAXPROCS="1", PASLANG_MAXPROCS="1")
    expected = (Path(__file__).resolve().parents[3] / "examples/pasroutines/cond.out").read_bytes()
    commands = {name: [args.directory.resolve() / name] for name in ("pas", "go", "rust")}
    orders = list(permutations(commands))
    writer = csv.DictWriter(sys.stdout, fieldnames=list(commands), lineterminator="\n")
    writer.writeheader()
    rows = []
    for i in range(-len(orders), args.rounds):
        row = {}
        for name in orders[i % len(orders)]:
            start = time.perf_counter_ns()
            # Bound the whole driver externally. A per-process timeout can
            # add a millisecond of waitpid polling to a sub-ms sample.
            result = subprocess.run(commands[name], capture_output=True, env=env, check=True)
            row[name] = time.perf_counter_ns() - start
            if result.stdout != expected or result.stderr:
                raise ValueError(f"{name} produced unexpected output")
        if i >= 0:
            rows.append(row)
            writer.writerow(row)

    for name in commands:
        times = [row[name] / 1000 for row in rows]
        print(name, "Q1, median, Q3 (us)", *statistics.quantiles(times, method="inclusive"),
              file=sys.stderr)


if __name__ == "__main__":
    main()
