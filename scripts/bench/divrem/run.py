#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Time a dependent walk through the mailbox slots in all 24 orders twice."""
import csv
import itertools
import os
from pathlib import Path
import random
import resource
import subprocess
import sys


def expected():
    # Build the permutation from the two dimensions, then sum whole cycles.
    slots = [row * 1024 + col for col in range(1024) for row in range(75)]
    cycle = []
    n = 317
    while True:
        n = slots[n]
        cycle.append(n)
        if n == 317:
            break
    full, tail = divmod(50_000_000, len(cycle))
    return f"{cycle[tail - 1]} {full * sum(cycle) + sum(cycle[:tail])}\n".encode()


def cpu_us():
    u = resource.getrusage(resource.RUSAGE_CHILDREN)
    return round((u.ru_utime + u.ru_stime) * 1_000_000)


def main():
    directory = Path(sys.argv[1]).resolve()
    if len(os.sched_getaffinity(0)) != 1:
        sys.exit("select one CPU with taskset")
    env = dict(os.environ, GOMAXPROCS="1", PASLANG_MAXPROCS="1")
    orders = list(itertools.permutations(("paslang", "c", "rust", "go")))
    random.Random(902).shuffle(orders)
    wanted = expected()
    with (directory / "samples.csv").open("x") as stream:
        out = csv.writer(stream, lineterminator="\n")
        out.writerow("round position program ns cpu_us peak_kib minor major last total".split())
        for i, order in enumerate(orders + [p[::-1] for p in reversed(orders)], 1):
            for j, name in enumerate(order, 1):
                before = cpu_us()
                run = subprocess.run([directory / "launch", directory / (name + "-native")],
                                     capture_output=True, check=True, env=env, timeout=30)
                cpu = cpu_us() - before
                if run.stdout != wanted:
                    sys.exit(f"{name} returned {run.stdout!r}, expected {wanted!r}")
                ns, minor, major, peak = map(int, run.stderr.split())
                out.writerow([i, j, name, ns, cpu, peak, minor, major, *map(int, wanted.split())])
                stream.flush()


if __name__ == "__main__":
    main()
