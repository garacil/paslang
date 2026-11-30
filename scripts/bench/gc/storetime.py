# This file is part of paslang's benchmarks.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# GPL version 3 or later. See COPYING.

"""Median wall time of each binary for one mode, rounds interleaved.

usage: storetime.py ROUNDS MODE BINARY...
Every binary must print the same checksum for the mode.
"""
import statistics
import subprocess
import sys
import time


def main():
    if len(sys.argv) < 4:
        raise SystemExit(__doc__)
    rounds, mode, binaries = int(sys.argv[1]), sys.argv[2], sys.argv[3:]
    times = {binary: [] for binary in binaries}
    outputs = {}
    for trial in range(rounds):
        order = binaries if trial % 2 == 0 else binaries[::-1]
        for binary in order:
            start = time.perf_counter()
            run = subprocess.run([binary, mode], capture_output=True, timeout=600)
            times[binary].append(time.perf_counter() - start)
            outputs.setdefault(binary, set()).add((run.returncode, run.stdout))
    best = min(statistics.median(values) for values in times.values())
    for binary in binaries:
        middle = statistics.median(times[binary])
        print(f"{mode:5} {binary:28} {middle * 1000:9.1f} ms  x{middle / best:6.2f}")
    answers = {frozenset(seen) for seen in outputs.values()}
    if len(answers) != 1 or any(len(seen) != 1 or next(iter(seen))[0] != 0 for seen in outputs.values()):
        raise SystemExit("storetime: the binaries disagree or one failed")


if __name__ == "__main__":
    main()
