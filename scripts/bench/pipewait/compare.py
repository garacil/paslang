# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the three pipewait executables on one CPU on GNU/Linux and print nanoseconds."""
import argparse
import csv
from itertools import permutations
import os
from pathlib import Path
import statistics
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="directory containing pas, go and rust")
    parser.add_argument("--cpu", type=int, required=True)
    parser.add_argument("--rounds", type=int, default=60)
    args = parser.parse_args()
    if args.cpu not in os.sched_getaffinity(0) or args.rounds < 2:
        parser.error("select an available CPU and at least two rounds")
    env = dict(os.environ, GOMAXPROCS="1", PASLANG_MAXPROCS="1")
    names = ("pas", "go", "rust")
    orders = list(permutations(names))
    columns = [f"{name}_{batch}" for name in names for batch in ("first", "second")]
    writer = csv.DictWriter(sys.stdout, fieldnames=columns, lineterminator="\n")
    writer.writeheader()
    rows = []
    for i in range(-1, args.rounds):
        row = {}
        for name in orders[i % len(orders)]:
            output = subprocess.check_output(
                ["taskset", "-c", str(args.cpu), args.directory.resolve() / name],
                env=env, text=True, timeout=30)
            checksum, first, second = map(int, output.split())
            if checksum != 2080 or min(first, second) <= 0:
                raise ValueError((name, output))
            row[f"{name}_first"] = first
            row[f"{name}_second"] = second
        if i >= 0:
            writer.writerow(row)
            rows.append(row)
    for col in columns:
        q = statistics.quantiles([row[col] / 1000 for row in rows], method="inclusive")
        print(col, "Q1, median, Q3 (us)", *q, file=sys.stderr)


if __name__ == "__main__":
    main()
