#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the SHM workers, one language at a time. Linux, little endian."""
import argparse
import csv
import itertools
import mmap
import os
import select
from pathlib import Path
import statistics
import struct
import subprocess
import sys
import tempfile
import time

CASES = ('read', 'write', 'random-read', 'random-write', 'exchange',
         'add', 'cas', 'snapshot')
SIZES = (8, 64, 256, 4096, 65536)
LANGS = ('paslang', 'go', 'rust')
PAGE = 4096


def cases(small):
    for size in SIZES:
        records = (131072 if small else 4194304) // size
        for mode in range(4):
            yield mode, size, 1, mode % 2, 2 if small else 32, records
        yield 4, size, 2, 1, 128 if small else max(4096, min(131072, 134217728 // size)), 1
        for writers, readers in ((1, 1), (1, 32), (8, 24)):
            yield 7, size, writers + readers, writers, 128 if small else max(
                1024, min(262144, 33554432 // size)), 64
    for mode in (5, 6):
        for count in (1, 8):
            yield mode, 8, count, count, 2048 if small else 4194304 // count, 1


def check(ok, *info):
    if not ok:
        raise RuntimeError(info)


def verify(buf, results, mode, size, count, writers, n, records):
    words = size // 8
    total = sum(row[2] for row in results)
    check(struct.unpack_from('<Q', buf)[0] == count, 'barrier')
    if mode in (0, 2):
        check(total == n * records * words * 257 // 2, 'sum', total)
    if mode in (1, 3):
        slot = 0
        # The LCG visits every record exactly once per pass.
        for k in range(records):
            slot = k if mode == 1 else (slot * 1664525 + 1013904223) % records
            start = PAGE + slot * size
            check(buf[start:start+size] == struct.pack('<Q', k + n) * words, 'write', k)
    if mode == 4:
        check(total == words * n * (n + 1) // 2, 'exchange', total)
        times = sorted(struct.unpack_from(f'<{n}Q', buf, PAGE + 128 + size))
        check(times[0] > 0, 'clock')
        return [times[(n * percentile - 1) // 1000] for percentile in (500, 990, 999)]
    if mode in (5, 6):
        end = n * count
        check(struct.unpack_from('<Q', buf, PAGE)[0] == end and
              total == end * (end - 1) // 2, 'counter', total)
    if mode == 7:
        for i in range(n - 63, n + 1):
            for w in range(writers):
                start = PAGE + (w * 64 + i % 64) * (size // 64 + 1) * 64
                expected = struct.pack('<Q', 2 * i) + struct.pack('<Q', i) * words
                check(buf[start:start+len(expected)] == expected, 'snapshot', i, w)
    return ['', '', '']


def launch(command, cpus, name, args):
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    children, results, usage = [], [], []
    deadline = time.monotonic() + 60
    peak = 0

    def receive(child):
        # Workers await input after each line. Keep even a partial line
        # under the same deadline as startup, measurement and shutdown.
        line = bytearray()
        while not line.endswith(b'\n'):
            remaining = deadline - time.monotonic()
            check(remaining > 0 and select.select([child.stdout], [], [], remaining)[0],
                  'timeout', child.args)
            chunk = os.read(child.stdout.fileno(), 256)
            check(chunk, 'early exit', child.args)
            line.extend(chunk)
            check(len(line) <= 256, 'oversize output', child.args)
        return line

    try:
        for i in range(args[3]):
            params = [name, *args[:2], i, *args[3:]]
            cmd = [*command, *map(str, params)]
            if cpus:
                # Share a reader CPU before sharing a writer on a 32-way host.
                cpu = cpus[-1] if i == len(cpus) == 32 else cpus[i % len(cpus)]
                cmd = ['taskset', '-c', str(cpu), *cmd]
            children.append(subprocess.Popen(cmd, env=env, stdin=subprocess.PIPE,
                                             stdout=subprocess.PIPE))
        for child in children:
            check(receive(child) == b'ready\n', 'startup', child.args)
        for child in children:
            child.stdin.write(b'go\n')
            child.stdin.flush()
        for child in children:
            row = list(map(int, receive(child).split()))
            check(len(row) == 4 and row[1] > row[0], 'invalid output', row)
            results.append(row)
        if not cpus:
            # Functional tests need neither affinity nor resource sampling.
            for child in children:
                child.stdin.close()
                check(child.wait(timeout=max(0, deadline - time.monotonic())) == 0,
                      'worker failed', child.args)
            return results, usage, peak
        for child in children:
            # VmHWM describes the exec image. wait4 also counts the launcher.
            status = Path(f'/proc/{child.pid}/status').read_text().splitlines()
            peak += next(int(x.split()[1]) for x in status if x.startswith('VmHWM:'))
            child.stdin.close()
        for child in children:
            fd = os.pidfd_open(child.pid)
            try:
                remaining = max(0, deadline - time.monotonic())
                check(select.select([fd], [], [], remaining)[0], 'exit timeout', child.args)
                _, status, ru = os.wait4(child.pid, 0)
                child.returncode = os.waitstatus_to_exitcode(status)
                check(child.returncode == 0, child.args, status)
                usage.append(ru)
            finally:
                os.close(fd)
    finally:
        for child in children:
            if child.returncode is None:
                child.kill()
                child.wait()
            child.stdin.close()
            child.stdout.close()
    return results, usage, peak


def run(command, cpus, case):
    mode, size, count, writers, n, records = case
    extent = records * size
    if mode == 4:
        extent += 128 + 8 * n
    if mode == 7:
        extent = (size // 64 + 1) * 64 * 64 * writers
    length = PAGE + extent
    with tempfile.NamedTemporaryFile(dir='/dev/shm', prefix='paslang-shm-') as f:
        os.posix_fallocate(f.fileno(), 0, length)
        with mmap.mmap(f.fileno(), length) as buf:
            if mode in (0, 2):
                block = struct.pack('<256Q', *range(1, 257))
                buf[PAGE:] = block * (extent // len(block))
            results, usage, peak = launch(command, cpus, Path(f.name).name,
                                    [length, mode, None, count, writers, size // 8, n, records-1])
            quantiles = verify(buf, results, *case)
    if not cpus:
        return
    start, end = min(r[0] for r in results), max(r[1] for r in results)
    ns = end - start
    operations = n * (records if mode < 4 else 1 if mode == 4 else count)
    return [CASES[mode], size, count, writers, operations, ns, ns / operations,
            operations * size / ns, *quantiles, sum(r[3] for r in results),
            sum((u.ru_utime + u.ru_stime) for u in usage),
            peak, sum(u.ru_minflt for u in usage),
            sum(u.ru_majflt for u in usage), max(r[0] for r in results) - start]


def report(path):
    """Compare complete three-language runs, retaining unrounded medians."""
    rows = {}
    with path.open(newline='') as source:
        for row in csv.DictReader(source):
            key = row['mode'], int(row['bytes']), int(row['processes']), int(row['writers'])
            trial = int(row['round']), row['language']
            samples = rows.setdefault(key, {})
            check(trial not in samples, 'duplicate sample', key, trial)
            samples[trial] = row
    check(rows, 'empty input')
    rounds = 1 + max(i for samples in rows.values() for i, _ in samples)
    expected = set(itertools.product(range(rounds), LANGS))
    output = csv.writer(sys.stdout, lineterminator='\n')
    output.writerow(['mode', 'bytes', 'processes', 'writers', 'metric', *LANGS, 'fastest'])
    for key, samples in rows.items():
        check(samples.keys() == expected, 'incomplete series', key)
        check(len({r['operations'] for r in samples.values()}) == 1, 'operation counts', key)
        metrics = ['ns_per_op']
        if key[0] == 'exchange':
            metrics.extend(['p50_ns', 'p99_ns', 'p999_ns'])
        for metric in metrics:
            values = [statistics.median(float(samples[i, lang][metric]) for i in range(rounds))
                      for lang in LANGS]
            best = ' '.join(lang for lang, v in zip(LANGS, values) if v == min(values))
            output.writerow([*key, metric, *values, best])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--report', action='store_true',
                        help='read a CSV file in place of the binary directory and print medians')
    parser.add_argument('--cpu-order', help='comma-separated permutation of the allowed CPUs')
    parser.add_argument('--small', action='store_true')
    parser.add_argument('--only', choices=LANGS)
    parser.add_argument('--runner')
    parser.add_argument('--suffix', default='native')
    parser.add_argument('--case', choices=CASES)
    parser.add_argument('--rounds', type=int, default=6)
    args = parser.parse_args()
    if args.report:
        report(args.directory)
        return
    cpus = sorted(os.sched_getaffinity(0))
    if args.cpu_order is not None:
        order = [int(x) for x in args.cpu_order.split(',')]
        check(sorted(order) == cpus, 'expected every allowed CPU exactly once', cpus)
        cpus = order
    languages = [args.only] if args.only else LANGS
    check(args.rounds > 0, "rounds must be positive")
    orders = itertools.cycle(itertools.permutations(languages))
    writer = csv.writer(sys.stdout, lineterminator='\n')
    writer.writerow(['round', 'language', 'mode', 'bytes', 'processes', 'writers',
                     'operations', 'ns', 'ns_per_op', 'GB_per_s', 'p50_ns', 'p99_ns',
                     'p999_ns', 'retries', 'cpu_s', 'sum_peak_KiB', 'minor', 'major',
                     'start_skew_ns'])
    for iteration in range(args.rounds):
        order = next(orders)
        for case in cases(args.small):
            if args.case and CASES[case[0]] != args.case:
                continue
            for lang in order:
                cmd = [args.directory / (lang + '-' + args.suffix)]
                if args.runner:
                    cmd.insert(0, args.runner)
                writer.writerow([iteration, lang, *run(cmd, cpus, case)])
                sys.stdout.flush()


if __name__ == '__main__':
    main()
