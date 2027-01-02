#!/usr/bin/env python3
# Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run both cases of announce on one CPU, in balanced rounds.

    run.py DIRECTORY paslang c rust go [--rounds 24] [--waits 200000]

Each half of the rounds takes the orders in a shuffled sequence and the
other half reverses it. The report gives the medians of the time and of the
processor time for a wait, and the paired change of the first program
against the others with 95% intervals, resampling whole rounds 10,000 times.
"""
import argparse
import csv
import itertools
import os
from pathlib import Path
import random
import statistics
import subprocess


def measure(program, case, waits, env):
    child = subprocess.Popen([program, case, str(waits)], env=env, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, text=True)
    text = child.stdout.read()
    _, status, usage = os.wait4(child.pid, 0)
    child.returncode = os.waitstatus_to_exitcode(status)
    words = text.split()
    got = dict(zip(words[::2], words[1::2]))
    expected = {'waits': str(waits), 'wrong': '0', 'sum': str(waits * (waits + 1) // 2)}
    if child.returncode or {k: got.get(k) for k in expected} != expected:
        raise ValueError(f'{program} {case} ended with {child.returncode}: {text!r}')
    return int(got['ns']) / waits, (usage.ru_utime + usage.ru_stime) * 1e9 / waits


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('directory', type=Path)
    parser.add_argument('programs', nargs='+')
    parser.add_argument('--rounds', type=int, default=24)
    parser.add_argument('--waits', type=int, default=200_000)
    args = parser.parse_args()
    if args.rounds < 2 or args.rounds % 2:
        parser.error('--rounds takes an even number')
    if len(os.sched_getaffinity(0)) != 1:
        parser.error('run it on one CPU, as with taskset -c 11')
    directory = args.directory.resolve()
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    orders = list(itertools.permutations(args.programs))
    random.Random(925).shuffle(orders)
    half = [orders[i % len(orders)] for i in range(args.rounds // 2)]
    cases = ('park', 'turn')
    values = {(c, m, p): [] for c in cases for m in ('ns', 'cpu') for p in args.programs}
    with (directory / 'announce.csv').open('x') as out:
        table = csv.writer(out, lineterminator='\n')
        table.writerow('round position program case ns_wait cpu_ns_wait'.split())
        for i, order in enumerate(half + [o[::-1] for o in reversed(half)], 1):
            for j, program in enumerate(order, 1):
                for case in cases:
                    ns, cpu = measure(directory / program, case, args.waits, env)
                    table.writerow([i, j, program, case, f'{ns:.2f}', f'{cpu:.2f}'])
                    values[case, 'ns', program].append(ns)
                    values[case, 'cpu', program].append(cpu)
    first, *others = args.programs
    for case, metric in itertools.product(cases, ('ns', 'cpu')):
        mine = values[case, metric, first]
        print(case, metric, ' '.join(f'{p} {statistics.median(values[case, metric, p]):.1f}'
                                     for p in args.programs))
        for other in others:
            change = [a - b for a, b in zip(mine, values[case, metric, other])]
            rng = random.Random(925)
            draws = sorted(statistics.median(rng.choices(change, k=len(change))) for _ in range(10_000))
            print(f'  {first} - {other}: {statistics.median(change):+.1f} '
                  f'[{draws[250]:+.1f}, {draws[9749]:+.1f}]')


if __name__ == '__main__':
    main()
