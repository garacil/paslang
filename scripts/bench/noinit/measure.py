# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rotate complete processes. Timings cover only each loop."""
import argparse
import csv
import os
from pathlib import Path
import statistics
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--reverse', action='store_true')
    parser.add_argument('--before', type=Path, help='optional older Paslang executable')
    args = parser.parse_args()
    programs = {key: Path(key + '-amd64') for key in ('paslang', 'rust', 'go')}
    if args.before:
        programs['before'] = args.before
    names = list(programs)
    if args.reverse:
        names.reverse()
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    writer = csv.writer(sys.stdout, lineterminator='\n')
    writer.writerow(['mode', 'round', 'order', 'compiler', 'calls', 'sum', 'ns'])
    count = 200_000
    for mode in ('global', 'local', 'scratch', 'copy'):
        samples = {name: [] for name in names}
        expected = sum(255 + (i & 255) for i in range(count)) if mode == 'copy' else 0
        for seq in range(13):
            pos = seq % len(names)
            for rank, name in enumerate(names[pos:] + names[:pos]):
                out = subprocess.run([programs[name].resolve(), mode, str(count)],
                                     env=env, check=True, capture_output=True, timeout=30)
                total, ns = map(int, out.stdout.split())
                if total != expected or ns <= 0 or out.stderr:
                    raise RuntimeError((name, mode, out))
                writer.writerow([mode, seq, rank, name, count, total, ns])
                if seq:
                    samples[name].append(ns / count)
        for name in names:
            q = statistics.quantiles(samples[name], method='inclusive')
            print(mode, name, *(f'{x:.3f}' for x in q), file=sys.stderr)


if __name__ == '__main__':
    main()
