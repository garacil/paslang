#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run programs that keep 4,800 idle connections in balanced rounds.

    run.py DIRECTORY paslang c rust go [--rounds 48]

DIRECTORY holds launch and the programs. Each half of the rounds takes the
orders in a shuffled sequence and the other half reverses it. The report
gives medians and the paired change of the first program against the others
with 95% intervals, resampling whole rounds 10,000 times.
"""
import argparse
import csv
import itertools
import os
from pathlib import Path
import random
import resource
import statistics
import subprocess


def cpu_us():
    u = resource.getrusage(resource.RUSAGE_CHILDREN)
    return round((u.ru_utime + u.ru_stime) * 1_000_000)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('directory', type=Path)
    parser.add_argument('programs', nargs='+')
    parser.add_argument('--rounds', type=int, default=48)
    args = parser.parse_args()
    if args.rounds < 2 or args.rounds % 2:
        parser.error('--rounds takes an even number')
    directory = args.directory.resolve()
    hard = resource.getrlimit(resource.RLIMIT_NOFILE)[1]
    resource.setrlimit(resource.RLIMIT_NOFILE, (hard, hard))
    procs = str(len(os.sched_getaffinity(0)))
    env = dict(os.environ, GOMAXPROCS=procs, PASLANG_MAXPROCS=procs)
    want = 0
    for i, r in itertools.product(range(4800), (1, 2)):
        same = (i * 7 + 4) % 256 // 2 % 24 == (i * 7 + 5) % 256 // 2 % 24
        want += sum((i * 7 + r + k) % 256 for k in range(1, 65) if k != 2) + (2 if r == 2 and same else 1)
    want = b'%d\n' % want
    orders = list(itertools.permutations(args.programs))
    random.Random(912).shuffle(orders)
    half = [orders[i % len(orders)] for i in range(args.rounds // 2)]
    names = 'ns cpu_us peak_kib minor'.split()
    values = {p: {n: [] for n in names} for p in args.programs}
    with (directory / 'idle.csv').open('x') as out:
        table = csv.writer(out, lineterminator='\n')
        table.writerow(['round', 'position', 'program', *names, 'major'])
        for i, order in enumerate(half + [o[::-1] for o in reversed(half)], 1):
            for j, program in enumerate(order, 1):
                before = cpu_us()
                run = subprocess.run([directory / 'launch', directory / program], env=env,
                                     capture_output=True, timeout=60, check=True)
                cpu = cpu_us() - before
                if run.stdout != want:
                    raise ValueError(f'{program} returned {run.stdout!r}, not {want!r}')
                ns, minor, major, peak = map(int, run.stderr.split())
                table.writerow([i, j, program, ns, cpu, peak, minor, major])
                for name, value in zip(names, (ns, cpu, peak, minor)):
                    values[program][name].append(value)
    first, *others = args.programs
    for name in names:
        print(name, ' '.join(f'{p} {statistics.median(values[p][name]):.0f}' for p in args.programs))
        for other in others:
            change = [a - b for a, b in zip(values[first][name], values[other][name])]
            rng = random.Random(912)
            draws = sorted(statistics.median(rng.choices(change, k=len(change))) for _ in range(10_000))
            print(f'  {first} - {other}: {statistics.median(change):+.0f} [{draws[250]:+.0f}, {draws[9749]:+.0f}]')


if __name__ == '__main__':
    main()
