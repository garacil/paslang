# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare 4 by 16 tiles on one CPU. Only the programs' own intervals count."""
import argparse
import csv
import os
import statistics
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument('--reverse', action='store_true')
args = parser.parse_args()
if len(os.sched_getaffinity(0)) != 1:
    parser.error('pin to one CPU with taskset')
names = ['paslang', 'rust', 'go']
if args.reverse:
    names.reverse()
env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
writer = csv.writer(sys.stdout, lineterminator='\n')
writer.writerow(['depth', 'round', 'order', 'compiler', 'rounds', 'checksum', 'ns'])
for size in (576, 2304):
    rounds = 37748736 // size
    reference = None
    samples = {name: [] for name in names}
    for seq in range(13):
        pos = seq % len(names)
        for rank, name in enumerate(names[pos:] + names[:pos]):
            line = subprocess.check_output(
                ['./' + name + '-amd64', str(size), str(rounds)], env=env, timeout=60)
            checksum, ns = map(int, line.split())
            if reference is None:
                reference = checksum
            if checksum != reference or ns <= 0:
                raise ValueError((name, size, line))
            writer.writerow([size, seq, rank, name, rounds, checksum, ns])
            if seq:
                samples[name].append(ns / 1e6)
    for name in names:
        quartiles = statistics.quantiles(samples[name], n=4, method='inclusive')
        print(size, name, 'ms per 2,415,919,104 MACs, quartiles', *[round(t, 3) for t in quartiles],
              file=sys.stderr)
