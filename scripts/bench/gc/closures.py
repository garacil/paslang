#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the closure comparisons and a separate Paslang store control."""
import argparse
import csv
import itertools
import os
from pathlib import Path
import random
import statistics
import subprocess


def orders(programs, rounds, reverse):
    rng = random.Random(748)
    block = list(itertools.permutations(programs))
    if rounds < 1 or rounds % len(block):
        raise ValueError("use complete sets of launch orders")
    result = []
    for _ in range(rounds // len(block)):
        rng.shuffle(block)
        result.extend(block)
    if reverse:
        result = [order[::-1] for order in reversed(result)]
    return [rng.choice(block) for _ in range(4)] + result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--cpu", required=True, type=int)
    parser.add_argument("--rounds", default=48, type=int)
    parser.add_argument("--previous", action="store_true")
    args = parser.parse_args()
    folder = args.directory.resolve()
    os.sched_setaffinity(0, {args.cpu})
    env = dict(os.environ, GOMAXPROCS="1", PASLANG_MAXPROCS="1")
    env = {k: v for k, v in env.items() if not k.startswith("PASLANG_GC")}
    names = (["previous"] if args.previous else []) + ["paslang", "go", "rust"]
    with args.output.open("x") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow("series case round position program ns minor major peak_KiB output status".split())
        for series in ("forward", "reverse"):
            for case, expected in (("closures", b"31999926751128\n"),
                                   ("readplace", b"32768 826288598\n"),
                                   ("heapstore", b"2080\n")):
                control = case == "heapstore"
                programs = ["pointer", "callback"] if control else names
                results = {name: [] for name in programs}
                for number, order in enumerate(orders(programs, args.rounds, series == "reverse"), -4):
                    for position, name in enumerate(order):
                        command = [folder / "launch"]
                        if control:
                            command.extend([folder / case, name])
                        else:
                            command.append(folder / f"{case}-{name}")
                        source = folder / "short" if case == "readplace" else Path(os.devnull)
                        with source.open("rb") as f:
                            child = subprocess.run(command, env=env, stdin=f, capture_output=True,
                                                   check=True, timeout=60)
                        if child.stdout != expected:
                            raise ValueError(f"{command} returned {child.stdout!r}")
                        ns, minor, major, peak = map(int, child.stderr.split())
                        writer.writerow([series, case, number, position, name, ns, minor, major,
                                         peak, child.stdout.decode().strip(), child.returncode])
                        if number >= 0:
                            results[name].append((ns / 1e6, minor, peak))
                    stream.flush()
                for name, rows in results.items():
                    times, faults, memory = zip(*rows)
                    q = statistics.quantiles(times, n=4, method="inclusive")
                    print(series, case, name, *(f"{v:.3f}" for v in q),
                          statistics.median(faults), statistics.median(memory), flush=True)


if __name__ == "__main__":
    main()
