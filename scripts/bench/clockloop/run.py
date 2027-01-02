#!/usr/bin/env python3
# Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run a loop on the clock beside a sleeper on one CPU, in balanced rounds.

    run.py DIRECTORY paslang c rust go [--rounds 24] [--sleeps 100]

Each half of the rounds takes the orders in a shuffled sequence and the
other half reverses it. The report gives the medians of each run's p50 and
p99 of the wait and of its time for a read, and the paired change of the
first program against the others with 95% intervals, resampling whole
rounds 10,000 times.
"""
import argparse
import csv
import itertools
import os
from pathlib import Path
import random
import statistics
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('directory', type=Path)
    parser.add_argument('programs', nargs='+')
    parser.add_argument('--rounds', type=int, default=24)
    parser.add_argument('--sleeps', type=int, default=100)
    args = parser.parse_args()
    if args.rounds < 2 or args.rounds % 2:
        parser.error('--rounds takes an even number')
    if len(os.sched_getaffinity(0)) != 1:
        parser.error('run it on one CPU, as with taskset -c 11')
    directory = args.directory.resolve()
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    orders = list(itertools.permutations(args.programs))
    random.Random(924).shuffle(orders)
    half = [orders[i % len(orders)] for i in range(args.rounds // 2)]
    names = {'p50_ns': 0, 'p99_ns': 0, 'read_ns': 2}
    values = {p: {n: [] for n in names} for p in args.programs}
    with (directory / 'clockloop.csv').open('x') as out:
        table = csv.writer(out, lineterminator='\n')
        table.writerow('round position program p50_ns p99_ns max_ns reads loop_ns'.split())
        for i, order in enumerate(half + [o[::-1] for o in reversed(half)], 1):
            for j, program in enumerate(order, 1):
                run = subprocess.run([directory / program, str(args.sleeps)], env=env,
                                     capture_output=True, text=True, timeout=120, check=True)
                words = run.stdout.split()
                got = dict(zip(words[::2], map(int, words[1::2])))
                if got['wakes'] != args.sleeps or got['back'] or run.stderr:
                    raise ValueError(f'{program} returned {run.stdout!r}, {run.stderr!r}')
                table.writerow([i, j, program, *(got[k] for k in 'p50 p99 max reads ns'.split())])
                for name, value in zip(names, (got['p50'], got['p99'], got['ns'] / got['reads'])):
                    values[program][name].append(value)
    first, *others = args.programs
    for name, digits in names.items():
        print(name, ' '.join(f'{p} {statistics.median(values[p][name]):.{digits}f}' for p in args.programs))
        for other in others:
            change = [a - b for a, b in zip(values[first][name], values[other][name])]
            rng = random.Random(924)
            draws = sorted(statistics.median(rng.choices(change, k=len(change))) for _ in range(10_000))
            print(f'  {first} - {other}: {statistics.median(change):+.{digits}f} '
                  f'[{draws[250]:+.{digits}f}, {draws[9749]:+.{digits}f}]')


if __name__ == '__main__':
    main()
