#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Measure the four echo programs in all 24 orders. See README.md for builds."""
import argparse
import csv
from itertools import permutations
import os
from pathlib import Path
import random
import resource
import subprocess
import sys


def cpu_us():
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    return round(1e6 * (usage.ru_utime + usage.ru_stime))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--reverse', action='store_true', help='reverse the full sequence of launches')
    parser.add_argument('--retained', action='store_true', help='hold and check a 5 MiB cache across the exchange')
    args = parser.parse_args()
    folder = args.directory.resolve()
    cpus = sorted(os.sched_getaffinity(0))
    cores = set()
    for cpu in cpus:
        path = Path(f'/sys/devices/system/cpu/cpu{cpu}/topology')
        cores.add(tuple((path / name).read_text() for name in ('physical_package_id', 'core_id')))
    if len(cpus) != 4 or len(cores) != 4:
        parser.error('select four physical cores with taskset')

    expected = 64 * sum((i & 255) + (i >> 8) for i in range(2000))
    options = []
    if args.retained:
        options.append('--retained')
        expected += sum((page + 1) & 255 for page in range(5 * 256))
    programs = ['paslang', 'c', 'rust', 'go']
    orders = list(permutations(programs))
    random.Random(892).shuffle(orders)
    if args.reverse:
        orders = [order[::-1] for order in reversed(orders)]
    out = csv.writer(sys.stdout, lineterminator='\n')
    out.writerow('cores round position program ns minor major peak_kib cpu_us checksum'.split())
    try:
        for index, order in enumerate(orders, 1):
            for count in ((1, 4) if index % 2 else (4, 1)):
                os.sched_setaffinity(0, cpus[-count:])
                env = dict(os.environ, GOMAXPROCS=str(count), PASLANG_MAXPROCS=str(count))
                for position, name in enumerate(order, 1):
                    before = cpu_us()
                    run = subprocess.run([folder / 'launch', folder / (name + '-native'), *options],
                                         capture_output=True, env=env, timeout=60, check=True)
                    cpu = cpu_us() - before  # Includes the small native launcher.
                    if run.stdout != f'{expected}\n'.encode():
                        raise ValueError(f'{name} returned {run.stdout!r}')
                    ns, minor, major, peak = map(int, run.stderr.split())
                    out.writerow([count, index, position, name, ns, minor, major, peak, cpu, expected])
                    sys.stdout.flush()
    finally:
        os.sched_setaffinity(0, cpus)


if __name__ == '__main__':
    main()
