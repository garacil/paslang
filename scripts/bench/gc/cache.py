# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run latefull under stackgrow/launch.c, once in each possible order."""

import argparse
import csv
from itertools import permutations
import os
from pathlib import Path
import random
import re
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path, help='launch and latefull-{paslang,go,rust}')
    parser.add_argument('--previous', type=Path, help='earlier Paslang binary')
    parser.add_argument('--reverse', action='store_true', help='mirror the entire sequence')
    args = parser.parse_args()
    cpus = os.sched_getaffinity(0)
    cores = set()
    for cpu in cpus:
        path = Path(f'/sys/devices/system/cpu/cpu{cpu}/topology')
        cores.add(tuple((path / item).read_text() for item in ('physical_package_id', 'core_id')))
    if len(cpus) != 4 or len(cores) != 4:
        parser.error('select four separate cores with taskset')
    env = dict(os.environ, GOMAXPROCS='4', PASLANG_MAXPROCS='4')
    folder = args.directory.resolve()
    programs = {lang: folder / ('latefull-' + lang) for lang in ('paslang', 'go', 'rust')}
    if args.previous:
        programs['previous'] = args.previous.resolve()
    orders = list(permutations(programs))
    random.Random(768).shuffle(orders)
    if args.reverse:
        orders = [order[::-1] for order in reversed(orders)]

    writer = csv.writer(sys.stdout, lineterminator='\n')
    writer.writerow(['workers', 'round', 'position', 'program', 'ms', 'checksum',
                     'elapsed_ns', 'minor_faults', 'major_faults', 'peak_kib'])
    for workers in ([4, 0] if args.reverse else [0, 4]):
        for trial, order in enumerate([tuple(programs)] + orders, -1):
            for position, name in enumerate(order):
                run = subprocess.run([folder / 'launch', programs[name], '20', str(workers)],
                                     capture_output=True, env=env, text=True, timeout=120, check=True)
                match = re.fullmatch(r'latefull ms ([1-9][0-9]*) sum (61460)\n', run.stdout)
                if not match or not re.fullmatch(r'\d+ \d+ \d+ [1-9]\d*\n', run.stderr):
                    raise ValueError(f'{name} returned {run.stdout!r} and {run.stderr!r}')
                writer.writerow([workers, trial, position, name, *match.groups(), *run.stderr.split()])
                sys.stdout.flush()


if __name__ == '__main__':
    main()
