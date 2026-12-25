#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Measure a fresh memfd and two independent views per iteration."""
import argparse
import csv
import itertools
import os
from pathlib import Path
import statistics
import subprocess
import sys

LANGUAGES = ('paslang', 'go', 'rust')
ORDERS = list(itertools.permutations(LANGUAGES))
CASES = ((4096, 4096), (65536, 1024), (1048576, 64))


def verify(size, count, checksum, elapsed):
    if checksum != size // 8 * count * (count + 2) or elapsed <= 0:
        raise ValueError((size, count, checksum, elapsed))


def measure(folder, rounds):
    out = csv.writer(sys.stdout, lineterminator='\n')
    out.writerow(('round', 'bytes', 'language', 'cycles', 'checksum', 'elapsed_ns'))
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    for r in range(rounds):
        for size, count in CASES:
            for name in ORDERS[r % len(ORDERS)]:
                cmd = [folder / (name + '-native'), str(size), str(count)]
                fields = subprocess.check_output(cmd, env=env, timeout=30).split()
                checksum, elapsed = map(int, fields)
                verify(size, count, checksum, elapsed)
                out.writerow((r + 1, size, name, count, checksum, elapsed))
            sys.stdout.flush()


def report(path):
    samples = {}
    with path.open() as fp:
        for row in csv.DictReader(fp):
            size, count = int(row['bytes']), int(row['cycles'])
            key = int(row['round']), size, row['language']
            if key in samples or (size, count) not in CASES:
                raise ValueError(row)
            elapsed = int(row['elapsed_ns'])
            verify(size, count, int(row['checksum']), elapsed)
            samples[key] = elapsed / count
    rounds, rest = divmod(len(samples), len(LANGUAGES) * len(CASES))
    if rest or not rounds or rounds % len(ORDERS):
        raise ValueError('incomplete series')
    out = csv.writer(sys.stdout, lineterminator='\n')
    out.writerow(('bytes', *LANGUAGES))
    for size, _ in CASES:
        groups = [[samples[r, size, name] for r in range(1, rounds + 1)]
                  for name in LANGUAGES]
        out.writerow([size] + [f'{statistics.median(s):.2f}' for s in groups])


if __name__ == '__main__':
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument('folder', type=Path, nargs='?')
    args.add_argument('--rounds', type=int, default=36)
    args.add_argument('--report', type=Path)
    opt = args.parse_args()
    if opt.report:
        report(opt.report)
    elif opt.folder and opt.rounds > 0 and opt.rounds % len(ORDERS) == 0:
        measure(opt.folder, opt.rounds)
    else:
        args.error('supply a binary directory and a positive multiple of six rounds')
