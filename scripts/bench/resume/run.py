#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run four resume programs in all 24 orders or compare two Paslang builds."""
import argparse
import csv
import itertools
import os
from pathlib import Path
import random
import resource
import subprocess

CHECKSUM = sum(n ^ task for task in range(4) for n in range(1, 2000001))


def cpu_us():
    u = resource.getrusage(resource.RUSAGE_CHILDREN)
    return round((u.ru_utime + u.ru_stime) * 1_000_000)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--reverse", action="store_true")
    mode.add_argument("--pairs", type=int,
                      help="alternate previous-native and paslang-native in an even number of pairs")
    args = parser.parse_args()
    directory = args.directory.resolve()
    if len(os.sched_getaffinity(0)) != 1:
        parser.error("select one processor with taskset")
    env = dict(os.environ, GOMAXPROCS="1", PASLANG_MAXPROCS="1")
    if args.pairs is not None:
        if args.pairs <= 0 or args.pairs % 2:
            parser.error("--pairs requires a positive even count")
        pair = ("previous", "paslang")
        orders = [pair if i % 2 == 0 else pair[::-1] for i in range(args.pairs)]
        stem = "pairs"
    else:
        orders = list(itertools.permutations(("paslang", "c", "rust", "go")))
        random.Random(913).shuffle(orders)
        if args.reverse:
            orders = [order[::-1] for order in orders[::-1]]
        stem = "reverse" if args.reverse else "first"
    with (directory / (stem + ".csv")).open("x") as out:
        summary = csv.writer(out, lineterminator="\n")
        summary.writerow("round position program ns cpu_us peak_kib minor major checksum".split())
        for i, order in enumerate(orders, 1):
            for j, program in enumerate(order, 1):
                before = cpu_us()
                run = subprocess.run([directory / "launch", directory / (program + "-native")],
                                     env=env, capture_output=True, timeout=120, check=True)
                cpu = cpu_us() - before
                if int(run.stdout) != CHECKSUM:
                    raise ValueError(f"{program} returned {run.stdout!r}")
                ns, minor, major, peak = map(int, run.stderr.split())
                summary.writerow([i, j, program, ns, cpu, peak, minor, major, CHECKSUM])
                out.flush()


if __name__ == "__main__":
    main()
