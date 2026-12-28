#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare inlined selection of a heap reference and check every checksum."""
import csv
import itertools
import os
from pathlib import Path
import random
import resource
import subprocess
import sys


def reference():
    total = 0
    for job in range(512):
        for slot in range(1024):
            start = job * 8192 + slot
            tag, serial = max(((n * 13 + 19) % 16384, n)
                              for n in range(start, start + 8192, 1024))
            total += serial + tag + job + slot
    return f"{total}\n".encode()


def main():
    directory = Path(sys.argv[1]).resolve()
    if len(os.sched_getaffinity(0)) != 4:
        raise SystemExit("use taskset to choose four cores")
    expected = reference()
    env = dict(os.environ, GOMAXPROCS="4", PASLANG_MAXPROCS="4")
    names = ("paslang", "c", "rust", "go")
    orders = list(itertools.permutations(names))
    random.Random(903).shuffle(orders)
    orders += [row[::-1] for row in reversed(orders)]
    with (directory / "samples.csv").open("x", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow("round position program ns cpu_us peak_kib minor major checksum".split())
        for number, row in enumerate(orders, 1):
            for position, name in enumerate(row, 1):
                before = resource.getrusage(resource.RUSAGE_CHILDREN)
                p = subprocess.run([directory / "launch", directory / (name + "-native")],
                                   capture_output=True, check=True, timeout=60, env=env)
                after = resource.getrusage(resource.RUSAGE_CHILDREN)
                if p.stdout != expected:
                    raise SystemExit(f"{name} returned {p.stdout!r}, expected {expected!r}")
                ns, minor, major, peak = map(int, p.stderr.split())
                cpu = after.ru_utime + after.ru_stime - before.ru_utime - before.ru_stime
                writer.writerow((number, position, name, ns, round(cpu * 1e6), peak,
                                 minor, major, int(p.stdout)))
                stream.flush()


if __name__ == "__main__":
    main()
