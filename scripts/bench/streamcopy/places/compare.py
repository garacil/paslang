#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Measure the same placements in each executable, rotating the order."""

import argparse
import csv
import os
from pathlib import Path
import statistics
import subprocess
import sys


def layouts():
    for n in (1, 2, 3, 4, 8, 16, 17, 32, 64, 128, 256, 512, 1024, 2048,
              8192, 16384, 32768, 65536, 131072, 262144):
        yield n, 0, 0, max(18, n // 4096 + 2), 1
    for x, y in ((1, 1), (32, 32), (64, 64), (2048, 2048), (0, 64),
                 (64, 0), (0, 32), (32, 0), (0, 1), (1, 0), (0, 2048)):
        yield 65536, x, y, 18, 1
    for pages in (17, -17, -18, 32, 129, 257):
        for y in (0, 64):
            yield 65536, 0, y, pages, 1
    for slots in (2, 4, 8, 16):
        for y in (0, 64):
            yield 65536, 0, y, 257, slots
    for n in (32768, 131072, 262144):
        for x, y in ((0, 64), (1, 1)):
            yield n, x, y, n // 4096 + 2, 1


def short_layouts():
    for n in (1, 33, 64, 127, 128, 129, 159, 160, 161, 255, 256, 257):
        for x, y in ((0, 0), (1, 0), (0, 1), (1, 1), (15, 31), (31, 15),
                     (0, 64), (64, 0)):
            yield n, x, y, 18, 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('executables', type=Path, nargs='+')
    parser.add_argument('--reverse', action='store_true',
                        help='reverse the cases and executable order for the second run')
    parser.add_argument('--short', action='store_true',
                        help='compare dynamic byte counts around the short copy boundaries')
    args = parser.parse_args()
    programs = [p.resolve(strict=True) for p in args.executables]
    cases = list(short_layouts() if args.short else layouts())
    if args.reverse:
        cases.reverse()
        programs.reverse()
    out = csv.writer(sys.stdout)
    out.writerow(['bytes', 'src', 'dst', 'pages', 'slots', 'passes', 'program',
                  'q1_ns', 'median_ns', 'q3_ns'])
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    for n, x, y, pages, slots in cases:
        count = min(1 << 20, (1 << 29) // n)
        inputs = list(map(str, (n, count, x, y, pages, slots)))
        samples = {p: [] for p in programs}
        for i in range(-1, 2 * len(programs)):
            start = i % len(programs)
            for program in programs[start:] + programs[:start]:
                output = subprocess.check_output([program, *inputs], env=env, text=True)
                ns, checksum = map(int, output.split())
                if checksum != count // 256 * 32640:
                    raise SystemExit(f'bad checksum from {program} for {inputs}')
                if i >= 0:
                    samples[program].append(ns / count)
        for program, times in samples.items():
            quartiles = statistics.quantiles(times, n=4)
            out.writerow([n, x, y, pages, slots, count, program,
                          *(f'{t:.3f}' for t in quartiles)])


if __name__ == '__main__':
    main()
