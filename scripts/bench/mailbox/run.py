#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run four mailbox programs in all 24 orders or compare two Paslang builds."""
import argparse
import csv
import itertools
import os
from pathlib import Path
import random
import resource
import subprocess


def expected():
    total = 0
    for client in range(64):
        state = [bytearray(1024) for _ in range(75)]
        for n in range(131 * 32):
            tag = (n + client) % 131
            value = (n + 3 * client) % 256
            slot = state[n % 75]
            if tag < 80:
                slot[n // 75] = value
            elif tag < 130:
                value = slot[n // 75 - 1] if n >= 75 else 0
            else:
                item = bytearray((client * 7 + i + 1) % 256 for i in range(64))
                item[:4] = bytes([n % 256, n // 256, client, tag])
                item[-1] = value
                total += sum(item)
            total += value
    return total


def cpu_us():
    u = resource.getrusage(resource.RUSAGE_CHILDREN)
    return round((u.ru_utime + u.ru_stime) * 1_000_000)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--reverse', action='store_true')
    mode.add_argument('--pairs', type=int, help='alternate previous-native and paslang-native in an even number of pairs')
    args = parser.parse_args()
    directory = args.directory.resolve()
    cpus = os.sched_getaffinity(0)
    cores = set()
    for cpu in cpus:
        path = Path(f'/sys/devices/system/cpu/cpu{cpu}/topology')
        cores.add(tuple((path / name).read_text() for name in ('physical_package_id', 'core_id')))
    if len(cpus) != 3 or len(cores) != 3:
        parser.error('select three physical cores with taskset')
    env = dict(os.environ, GOMAXPROCS='3', PASLANG_MAXPROCS='3')
    if args.pairs is not None:
        if args.pairs <= 0 or args.pairs % 2:
            parser.error('--pairs requires a positive even count')
        pair = ('previous', 'paslang')
        orders = (pair if i % 2 == 0 else pair[::-1] for i in range(args.pairs))
        stem = 'pairs'
    else:
        orders = list(itertools.permutations(('paslang', 'c', 'rust', 'go')))
        random.Random(896).shuffle(orders)
        if args.reverse:
            orders = [order[::-1] for order in orders[::-1]]
        stem = 'reverse' if args.reverse else 'first'
    checksum = str(expected()).encode()
    with (directory / (stem + '.csv')).open('x') as out, \
            (directory / (stem + '-deposits.csv')).open('x') as samples:
        summary = csv.writer(out, lineterminator='\n')
        times = csv.writer(samples, lineterminator='\n')
        summary.writerow('round position program ns cpu_us peak_kib minor major checksum p50_ns p99_ns p999_ns max_ns'.split())
        times.writerow('round position program pair batch ns'.split())
        for i, order in enumerate(orders, 1):
            for j, program in enumerate(order, 1):
                before = cpu_us()
                run = subprocess.run([directory / 'launch', directory / (program + '-native')],
                                     env=env, capture_output=True, timeout=60, check=True)
                cpu = cpu_us() - before
                result, *lines = run.stdout.splitlines()
                if result != checksum or len(lines) != 2048:
                    raise ValueError(f'{program} returned {result!r} and {len(lines)} latencies')
                durations = list(map(int, lines))
                if min(durations) <= 0:
                    raise ValueError(f'invalid clock sample from {program}')
                times.writerows((i, j, program, k // 32, k % 32, t) for k, t in enumerate(durations))
                ns, minor, major, peak = map(int, run.stderr.split())
                durations.sort()
                quantiles = [durations[(len(durations) * p - 1) // 1000] for p in (500, 990, 999, 1000)]
                summary.writerow([i, j, program, ns, cpu, peak, minor, major, int(result), *quantiles])
                samples.flush()
                out.flush()


if __name__ == '__main__':
    main()
