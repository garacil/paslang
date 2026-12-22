# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare the original positional reads and UDP loop in balanced orders."""
import argparse
import csv
import itertools
import os
from pathlib import Path
import select
import statistics
import subprocess
import sys
import tempfile
import time


def sample(exe, args, expected):
    start = time.monotonic_ns()
    with subprocess.Popen([exe, *args], stdout=subprocess.PIPE) as proc:
        fd = os.pidfd_open(proc.pid)
        try:
            if not select.select([fd], [], [], 30)[0]:
                proc.kill()
                raise TimeoutError((exe, args))
            _, status, usage = os.wait4(proc.pid, 0)
            wall = time.monotonic_ns() - start
            proc.returncode = os.waitstatus_to_exitcode(status)
        finally:
            os.close(fd)
        values = list(map(int, proc.stdout.read().split()))
    if proc.returncode or (values[:-1] if args else values) != expected:
        raise RuntimeError((exe, args, proc.returncode, values))
    elapsed = values[-1] if args else wall
    if elapsed <= 0:
        raise ValueError(elapsed)
    return (elapsed, wall, round(usage.ru_utime * 1e6), round(usage.ru_stime * 1e6),
            usage.ru_nvcsw, usage.ru_nivcsw, usage.ru_minflt)


def measure(writer, case, cpus, series, fixture):
    os.sched_setaffinity(0, cpus)
    clients = ['paslang', 'go', 'rust']
    if case == 'udp':
        count, expected = 8192, [68169728, 8192]
        prefix = 'udp/'
    else:
        count = 131072 if case == 'read' else 4096
        expected = [count * 255 // 2, 0]
        clients.append('raw')
        prefix = 'io/'
    orders = list(itertools.permutations(clients))
    if series == 'reverse':
        orders.reverse()
    observations = {name: [] for name in clients}
    rounds = 192 if case == "direct" else 96
    for i, order in enumerate([tuple(clients)] + orders * (rounds // len(orders))):
        for slot, name in enumerate(order):
            exe = prefix + ('paslang' if name == 'raw' else name) + '-amd64'
            mode = case if name != 'raw' else ('raw' if case == 'read' else 'raw-direct')
            row = sample(exe, [] if case == 'udp' else [mode, fixture], expected)
            if i:
                writer.writerow([series, case, len(cpus), i, slot, name, count, *row])
                observations[name].append(row[0] / (1e6 if case == 'udp' else count))
    for name, values in observations.items():
        print(series, case, len(cpus), name,
              *(round(v, 4) for v in statistics.quantiles(values, method='inclusive')),
              file=sys.stderr, flush=True)
    sys.stdout.flush()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('cpu', type=int)
    parser.add_argument('second', type=int, nargs='?')
    args = parser.parse_args()
    os.environ.update(GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    writer = csv.writer(sys.stdout, lineterminator='\n')
    writer.writerow('series case cpus round slot client count ns wall_ns user_us system_us '
                    'voluntary involuntary minor_faults'.split())
    with tempfile.TemporaryDirectory(dir='.') as work:
        fixture = Path(work) / 'data'
        fixture.write_bytes(bytes((i * 29 + 17) & 255 for i in range(256)) * 4096)
        for series in ('forward', 'reverse'):
            for case in ('read', 'direct', 'udp'):
                measure(writer, case, {args.cpu}, series, fixture)
            if args.second is not None:
                measure(writer, 'udp', {args.cpu, args.second}, series, fixture)


if __name__ == '__main__':
    main()
