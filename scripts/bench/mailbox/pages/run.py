#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check all distinct pages and time 4,096 page builds per process."""
import csv
import itertools
import json
import os
from pathlib import Path
import random
import resource
import subprocess
import sys


def expected(first):
    rows = [dict(body='received' if i & 7 else 'new "message"', id=i,
                 sender='test@example.org', size=64 + (i & 255), time=1700000000 + i)
            for i in range(first, first + 64)]
    return json.dumps(rows, separators=(',', ':')).encode()


def checksum(pages, n):
    total = sum(len(pages[i % 32]) + pages[i % 32][i] for i in range(n))
    return f'{total}\n'.encode()


def cpu_us():
    u = resource.getrusage(resource.RUSAGE_CHILDREN)
    return round((u.ru_utime + u.ru_stime) * 1_000_000)


def main():
    directory = Path(sys.argv[1]).resolve()
    if len(os.sched_getaffinity(0)) != 1:
        raise SystemExit('Select one CPU with taskset.')
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    pages = [expected(i * 64) for i in range(32)]
    proof = b''.join(p + b'\n' for p in pages) + checksum(pages, 32)
    result = checksum(pages, 4096)
    programs = ('paslang', 'c', 'rust', 'go')
    for name in programs:
        if subprocess.check_output([directory / name, 'check'], env=env) != proof:
            raise ValueError(f'Incorrect JSON from {name}')
    orders = list(itertools.permutations(programs))
    random.Random(908).shuffle(orders)
    with (directory / 'pages.csv').open('x') as out:
        writer = csv.writer(out, lineterminator='\n')
        writer.writerow('round position program ns cpu_us peak_kib minor major checksum'.split())
        for i, order in enumerate(orders + [o[::-1] for o in reversed(orders)], 1):
            for j, name in enumerate(order, 1):
                start = cpu_us()
                run = subprocess.run([directory / 'launch', directory / name], env=env,
                                     capture_output=True, timeout=60, check=True)
                cpu = cpu_us() - start
                if run.stdout != result:
                    raise ValueError(f'Incorrect checksum from {name}')
                ns, minor, major, peak = map(int, run.stderr.split())
                writer.writerow([i, j, name, ns, cpu, peak, minor, major, int(result)])
                out.flush()


if __name__ == '__main__':
    main()
