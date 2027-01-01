#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare the longest pauses of bursts.py runs, each directory one independent set.

Every launch counts, late ones too. The 95% intervals resample whole
blocks of each set with the same draws for every program, which keeps
the pairing. Elapsed and CPU time compare the means of the block medians.
"""

import argparse
import csv
from pathlib import Path
import random
from statistics import fmean, median

LIMITS = (300, 500, 1000)


def read(directory):
    """program -> block -> launches of (elapsed ms, CPU ms, longest pause us or None)"""
    found = {}
    with (directory / "samples.csv").open(newline="") as stream:
        for row in csv.DictReader(stream):
            launch = (int(row["elapsed_ns"]) / 1e6, (int(row["user_us"]) + int(row["system_us"])) / 1e3,
                      int(row["max_ns"]) / 1e3 if row["max_ns"] else None)
            found.setdefault(row["program"], {}).setdefault(int(row["block"]), []).append(launch)
    return found


class Series:
    """One program in all sets. A draw gives each (set, block) a weight."""

    def __init__(self, sets, name):
        self.blocks = [(i, b) for i, one in enumerate(sets) for b in one[name]]
        self.launches = {(i, b): sets[i][name][b] for i, b in self.blocks}
        self.middle = [{key: median(launch[k] for launch in v) for key, v in self.launches.items()} for k in (0, 1)]
        self.managed = next(iter(self.launches.values()))[0][2] is not None
        if self.managed:
            self.tail = sorted(((launch[2], key) for key, v in self.launches.items() for launch in v), reverse=True)
            self.over = [{key: sum(launch[2] > limit for launch in v) for key, v in self.launches.items()}
                         for limit in LIMITS]

    def mean(self, k, draw):
        return fmean(self.middle[k][key] for key in draw)

    def rank(self, weight, quantile):
        """The longest pause that QUANTILE of the launches do not pass."""
        total = sum(weight[key] * len(v) for key, v in self.launches.items())
        left = total - int(quantile * total)
        for value, key in self.tail:
            left -= weight[key]
            if left <= 0:
                return value
        return self.tail[-1][0]

    def metrics(self, draw):
        out = {"elapsed ms": self.mean(0, draw), "CPU ms": self.mean(1, draw)}
        if self.managed:
            weight = dict.fromkeys(self.blocks, 0)
            for key in draw:
                weight[key] += 1
            out["max p99 us"] = self.rank(weight, 0.99)
            for limit, over in zip(LIMITS, self.over):
                out[f"over {limit} us"] = sum(over[key] for key in draw)
        return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directories", nargs="+", type=Path)
    parser.add_argument("--candidate", default="paslang")
    parser.add_argument("--draws", type=int, default=2000)
    args = parser.parse_args()
    sets = [read(d) for d in args.directories]
    names = list(sets[0])
    for one in sets:
        if sorted(one) != sorted(names):
            parser.error("the sets have different programs")
    for directory, one in zip(args.directories, sets):
        print(directory)
        for name in names:
            launches = [launch for v in one[name].values() for launch in v]
            line = (f"  {name:10} n {len(launches)} elapsed {median(l[0] for l in launches):.2f} ms "
                    f"CPU {median(l[1] for l in launches):.2f} ms")
            if launches[0][2] is not None:
                peaks = sorted(l[2] for l in launches)
                line += (f" longest pause p50 {median(peaks):.0f} p99 {peaks[int(0.99 * len(peaks))]:.0f} "
                         f"worst {peaks[-1]:.0f} us over " +
                         " ".join(f"{limit}:{sum(p > limit for p in peaks)}" for limit in LIMITS))
            print(line)
    series = {name: Series(sets, name) for name in names}
    keys = series[args.candidate].blocks
    by_set = [[key for key in keys if key[0] == i] for i in range(len(sets))]
    chance = random.Random(893)
    draws = [[key for part in by_set for key in chance.choices(part, k=len(part))] for _ in range(args.draws)]
    point = {name: series[name].metrics(keys) for name in names}
    drawn = {name: [series[name].metrics(draw) for draw in draws] for name in names}
    print(f"all sets, {args.candidate} minus each program, 95% intervals of {args.draws} draws")
    for name in names:
        if name == args.candidate:
            continue
        for key, value in point[name].items():
            change = point[args.candidate][key] - value
            spread = sorted(a[key] - b[key] for a, b in zip(drawn[args.candidate], drawn[name]))
            low, high = spread[int(0.025 * args.draws)], spread[int(0.975 * args.draws) - 1]
            print(f"  {name:10} {key:12} {point[args.candidate][key]:9.2f} against {value:9.2f}  "
                  f"{change:+9.2f} [{low:+.2f}, {high:+.2f}]")


if __name__ == "__main__":
    main()
