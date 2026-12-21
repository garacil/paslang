# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

"""Measure the b28stack builds of paslang, Go and Rust with the wait4 launcher."""
import argparse
import csv
import itertools
import os
from pathlib import Path
import random
import statistics
import subprocess

EXPECTED = {'deep': b'30000000\n', 'many': b'60000000\n'}
WARMUPS = 4


def launch_orders(programs, rounds, reverse):
    # Reserve the last four orders for warmup. Dropping the first four
    # would make an otherwise complete set of permutations unbalanced.
    shuffle = random.Random(869)
    block = list(itertools.permutations(programs))
    orders = []
    while len(orders) < rounds + WARMUPS:
        shuffle.shuffle(block)
        orders += block
    warmups = orders[rounds:rounds + WARMUPS]
    orders = orders[:rounds]
    if reverse:
        orders = [order[::-1] for order in orders[::-1]]
        warmups = [order[::-1] for order in warmups[::-1]]
    return warmups + orders


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path, help='directory containing launch, paslang, go and rust executables')
    parser.add_argument('output', type=Path, help='new directory for samples.csv and medians.csv')
    parser.add_argument('--cpus', required=True, help='logical CPUs for every process, separated by commas')
    parser.add_argument('--rounds', type=int, default=48)
    parser.add_argument('--previous', type=Path, help='include this earlier paslang binary in each round')
    parser.add_argument('--reverse', action='store_true', help='run the same orders backwards')
    args = parser.parse_args()
    folder = args.directory.resolve()
    cpus = {int(cpu) for cpu in args.cpus.split(',')}
    os.sched_setaffinity(0, cpus)
    env = dict(os.environ, PASLANG_MAXPROCS=str(len(cpus)), GOMAXPROCS=str(len(cpus)))
    programs = {language: folder / language for language in ('paslang', 'go', 'rust')}
    if args.previous:
        programs = {'previous': args.previous.resolve(), **programs}
    if args.rounds < 2:
        parser.error('at least two measured rounds are required')
    orders = launch_orders(programs, args.rounds, args.reverse)
    args.output.mkdir()
    with (args.output / 'samples.csv').open('x') as raw, (args.output / 'medians.csv').open('x') as summary:
        samples = csv.writer(raw, lineterminator='\n')
        medians = csv.writer(summary, lineterminator='\n')
        samples.writerow(('case', 'round', 'position', 'program', 'nanoseconds', 'minor_faults',
                          'major_faults', 'peak_kib', 'status', 'output'))
        medians.writerow(('case', 'program', 'samples', 'q1_ms', 'median_ms', 'q3_ms',
                          'median_minor_faults', 'max_major_faults', 'median_peak_kib'))
        for case, expected in EXPECTED.items():
            observed = {name: [] for name in programs}
            for repeat in range(-WARMUPS, args.rounds):
                for position, name in enumerate(orders[repeat + WARMUPS]):
                    command = [folder / 'launch', programs[name], case]
                    child = subprocess.run(command, env=env, capture_output=True, check=True, timeout=60)
                    if child.stdout != expected:
                        raise ValueError(f'{command} returned {child.stdout!r}, expected {expected!r}')
                    elapsed, minor, major, peak = map(int, child.stderr.split())
                    samples.writerow((case, repeat, position, name, elapsed, minor, major, peak,
                                      child.returncode, child.stdout.decode().strip()))
                    if repeat >= 0:
                        observed[name].append((elapsed, minor, major, peak))
                raw.flush()
            for name in programs:
                times, minor, major, peaks = zip(*observed[name])
                quartiles = [f'{t / 1e6:.3f}' for t in statistics.quantiles(times, n=4, method='inclusive')]
                values = (case, name, len(times), *quartiles, statistics.median(minor), max(major),
                          statistics.median(peaks))
                medians.writerow(values)
                print(*values, flush=True)


if __name__ == '__main__':
    main()
