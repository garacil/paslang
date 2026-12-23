# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Collect dispatch samples and report microseconds. Run one program at a time."""
import argparse
import csv
import os
from pathlib import Path
import statistics
import subprocess

PROGRAMS = ('paslang', 'rust', 'go', 'manual', 'c', 'condition')
FIELDS = ('mean', 'p50', 'p95', 'p99', 'max')


def summary(values):
    series = sorted(values)
    n = len(series)
    return [round(x / 1000, 3) for x in
            (statistics.mean(series), series[n // 2], series[95*n // 100],
             series[99*n // 100], series[-1])]


def collect(folder, program, work, pause, spin, warm, count):
    args = [str(n) for n in (work, pause, spin, warm, count)]
    raw = subprocess.check_output(['./' + program, *args], timeout=120)
    (folder / f'{program}-{work}-{pause}.txt').write_bytes(raw)
    pairs = [tuple(map(int, row.split())) for row in raw.splitlines()]
    if len(pairs) != count or any(x < 0 or y < x + work * 1000 for x, y in pairs):
        raise ValueError(f'bad observations from {program} {args}')
    last, whole = zip(*pairs)
    return [program, *args, *summary(last), *summary(whole),
            *summary(t - work * 1000 for t in whole)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path)
    parser.add_argument('--spin', type=int, default=1500, help='microseconds')
    parser.add_argument('--historical', action='store_true',
                        help='300 rounds without warmup, 100 us bodies only')
    parser.add_argument('--programs', nargs='+', choices=PROGRAMS, default=PROGRAMS)
    args = parser.parse_args()
    if args.spin < 0 or len(os.sched_getaffinity(0)) < 16:
        parser.error('need a nonnegative budget and at least 16 available CPUs')
    if 'PASLANG_MAXPROCS' in os.environ or 'GOMAXPROCS' in os.environ:
        parser.error('unset PASLANG_MAXPROCS and GOMAXPROCS')
    args.folder.mkdir()
    with (args.folder / 'stats.csv').open('w', newline='') as table:
        writer = csv.writer(table)
        writer.writerow(['lang', 'work', 'pause', 'budget', 'warm', 'count'] +
                         [f'{k}_{v}' for k in ('last', 'whole', 'net') for v in FIELDS])
        programs = args.programs
        pauses = (0, 700, 8000) if args.historical else (0, 50, 100, 200, 700, 8000, 30000)
        for pause in pauses:
            count = 300 if args.historical or pause >= 8000 else 2000
            for work in ((100,) if args.historical else (20, 100)):
                for program in programs:
                    writer.writerow(collect(args.folder, program, work, pause, args.spin,
                                            0 if args.historical else 50, count))
                    table.flush()
            programs = programs[1:] + programs[:1]


if __name__ == '__main__':
    main()
