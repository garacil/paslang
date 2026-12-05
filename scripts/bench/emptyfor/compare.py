# This file is part of paslang's benchmarks.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# GPL version 3 or later. See COPYING.

"""Time the for loop of no body in paslang, Go and Rust on one processor."""
import argparse
import os
from pathlib import Path
import re
from statistics import median
import subprocess

PROGRAMS = ("paslang", "go", "go-v3", "rust", "rust-while")


def sample(binary, cpu):
    run = subprocess.run([binary], check=True, capture_output=True, text=True, timeout=120,
                         preexec_fn=lambda: os.sched_setaffinity(0, {cpu}))
    match = re.fullmatch(r"counter 2000000000 ns ([0-9]+)\n", run.stdout)
    if not match:
        raise ValueError(f"{binary}: unexpected output: {run.stdout!r}")
    return int(match[1])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bin_dir", type=Path, help="directory containing paslang, go, go-v3, rust and rust-while")
    parser.add_argument("--cpu", type=int, default=min(os.sched_getaffinity(0)), help="the logical CPU to run on")
    parser.add_argument("--rounds", type=int, default=5)
    args = parser.parse_args()
    folder = args.bin_dir.resolve()
    times = {name: [] for name in PROGRAMS}
    for _ in range(args.rounds):
        for name in PROGRAMS:
            times[name].append(sample(folder / name, args.cpu))
    for name in PROGRAMS:
        values = " ".join(f"{t / 1e6:.3f}" for t in times[name])
        print(f"{name}: median {median(times[name]) / 1e6:.3f} ms ({values})")
    mine = median(times["paslang"])
    behind = [name for name in PROGRAMS[1:] if mine > median(times[name])]
    if behind:
        raise SystemExit("paslang is behind " + ", ".join(behind))
    print("paslang is not behind any of them")


if __name__ == "__main__":
    main()
