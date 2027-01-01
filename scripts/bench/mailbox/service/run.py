#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare four builds of the mailbox service at a fixed request rate.

    run.py measure DIRECTORY --deposits 128 --seconds 12 --blocks 3
    run.py report DIRECTORY

DIRECTORY holds the load generator and the builds a, b, c and d. A block
runs them as ABCD, BDAC, CADB and DCBA, so each build takes every position
and follows every other one once. The builds of a round get the same
requests. The report compares d with each other build by whole rounds.

A group is a range of four CPUs, three for the service and the last for
the load. With one group the windows run one after another. With four the
builds of a round run at once and each build takes every group once in a
block. The faults and resident memory of each process are also kept once
a second from its first request on, which tells growth from a steady rate.
"""
import argparse
from bisect import bisect_right
from concurrent.futures import ThreadPoolExecutor
import csv
import gzip
import json
import os
from pathlib import Path
import random
import shutil
import subprocess
import tempfile
import time

ORDERS = ('abcd', 'bdac', 'cadb', 'dcba')
KINDS = ('signal', 'read', 'deposit')
DRAWS = 10_000


def check_journal(path, count):
    ids = set()
    with path.open() as lines:
        for line in lines:
            item = json.loads(line)
            if not 0 <= item['to'] < 32 or item['text'] != 'W' * 344:
                raise ValueError(f'journal entry {item["id"]} is wrong')
            ids.add(item['id'])
    if len(ids) != count:
        raise ValueError(f'{len(ids)} deposits in the journal, not {count}')


def faults_and_memory(pid):
    """Fields 10 and 24 of proc_pid_stat(5), after the name's parenthesis."""
    fields = Path(f'/proc/{pid}/stat').read_text().rsplit(')', 1)[1].split()
    return int(fields[7]), int(fields[21]) * os.sysconf('SC_PAGE_SIZE')


def window(directory, build, args, group, seed, samples):
    first, last = map(int, group.split('-'))
    env = {k: v for k, v in os.environ.items() if not k.startswith('PASLANG_')}
    env['PASLANG_MAXPROCS'] = '3'
    with tempfile.TemporaryDirectory(prefix='service-', dir='/dev/shm') as scratch:
        journal = Path(scratch) / 'journal'
        service = subprocess.Popen(['taskset', '-c', f'{first}-{last - 1}', directory / build, journal],
                                   env=env, stdout=subprocess.PIPE, text=True)
        try:
            word, port = service.stdout.readline().split()
            if word != 'ready':
                raise ValueError(f'{build} did not start')
            raw = Path(scratch) / 'samples'
            load = subprocess.Popen(
                ['taskset', '-c', str(last), directory / 'load', port, str(service.pid), str(args.warm),
                 str(args.seconds), str(args.deposits), str(seed), raw],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            growth, start, output = [], time.monotonic(), None
            while output is None:
                growth.append(faults_and_memory(service.pid))
                if len(growth) > args.warm + args.seconds + 60:
                    load.kill()
                try:
                    output, errors = load.communicate(timeout=max(0, start + len(growth) - time.monotonic()))
                except subprocess.TimeoutExpired:
                    pass
            if load.returncode or service.poll() is not None:
                raise ValueError(f'{build}: {errors.strip()}')
        finally:
            service.kill()
            service.wait()
            service.stdout.close()
        check_journal(journal, args.deposits * (args.warm + args.seconds))
        with raw.open('rb') as source, gzip.open(samples, 'xb', 6) as target:
            shutil.copyfileobj(source, target)
    return dict(line.split() for line in output.splitlines()), growth


def measure(directory, args):
    stem = f'rate{args.deposits}'
    fields = 'round position build seconds replies notices cpu_ns minor major rss'.split()
    path = directory / (stem + '.csv')
    done = len(list(csv.DictReader(path.open()))) if path.exists() else 0
    if done % 16:
        raise SystemExit(f'{path} ends inside a block')
    with path.open('a') as out, (directory / (stem + '-growth.csv')).open('a') as growth, \
            ThreadPoolExecutor(len(args.groups)) as pool:
        table = csv.DictWriter(out, fields, lineterminator='\n')
        seconds = csv.writer(growth, lineterminator='\n')
        if not done:
            table.writeheader()
            seconds.writerow('round build second minor rss'.split())
        for k in range(done // 4, done // 4 + 4 * args.blocks):
            running = [pool.submit(window, directory, build, args, args.groups[i % len(args.groups)], 909 + k,
                                   directory / f'{stem}-{k + 1}-{build}.gz') for i, build in enumerate(ORDERS[k % 4])]
            for position, (build, job) in enumerate(zip(ORDERS[k % 4], running), 1):
                row, rows = job.result()
                table.writerow(dict(row, round=k + 1, position=position, build=build, seconds=args.seconds))
                seconds.writerows((k + 1, build, second, *values) for second, values in enumerate(rows))
            out.flush()
            growth.flush()


def interval(values):
    values = sorted(values)
    return values[round(0.025 * (len(values) - 1))], values[round(0.975 * (len(values) - 1))]


def pooled(windows, permille, draws):
    """The nearest-rank quantile of the pooled samples in each draw of windows."""
    size = len(windows[0]) * len(windows)
    rank = (size * permille + 999) // 1000
    keep = size - rank + 1             # no draw needs a smaller sample of a window
    ordered = [sorted(w) for w in windows]
    values = sorted({v for w in ordered for v in w[-keep:]})
    below = [[bisect_right(w, v) for w in ordered] for v in values]
    result = []
    for draw in draws:
        low, high = 0, len(values) - 1
        while low < high:
            middle = (low + high) // 2
            counts = below[middle]
            if sum(counts[i] for i in draw) >= rank:
                high = middle
            else:
                low = middle + 1
        result.append(values[low])
    return result


def report_growth(path, draws):
    """Mean faults and memory at some seconds of the processes, and the change of the faults so far.

    The heaps grow in steps, one a cycle, and two builds take them at
    different moments. The faults of a window that ends inside the growth
    depend on that moment, so compare them once the memory is level."""
    values = {}
    for row in csv.DictReader(path.open()):
        values[int(row['round']), row['build'], int(row['second'])] = int(row['minor']), int(row['rss']) / 1048576
    rounds = max(k for k, _, _ in values)
    last = min(max(second for i, b, second in values if (i, b) == (k, build))
               for k in range(1, rounds + 1) for build in 'abcd')
    for second in [s for s in (2, 5, 10, 15, 20, 30, 40, 60) if s < last] + [last]:
        at = {b: [values[k, b, second] for k in range(1, rounds + 1)] for b in 'abcd'}
        text = f'  second {second:3}  MiB ' + ' '.join(f'{sum(m for _, m in at[b]) / rounds:.1f}' for b in 'abcd')
        text += f'  faults d {sum(f for f, _ in at["d"]) / rounds:.0f}'
        for b in 'abc':
            diff = [y[0] - x[0] for x, y in zip(at[b], at['d'])]
            low, high = interval(sum(diff[i] for i in d) / rounds for d in draws)
            text += f'  change from {b} {sum(diff) / rounds:+.0f} [{low:+.0f}, {high:+.0f}]'
        print(text)


def report(directory, args):
    for path in sorted(p for p in directory.glob('rate*.csv') if 'growth' not in p.name):
        rows = list(csv.DictReader(path.open()))
        rounds = len(rows) // 4
        if not rounds or len(rows) % 16:
            raise SystemExit(f'{path} ends inside a block')
        by = {(int(r['round']), r['build']): r for r in rows}
        rng = random.Random(909)
        draws = [rng.choices(range(rounds), k=rounds) for _ in range(DRAWS)]
        print(f'{path.stem}: {rounds} rounds, {sum(int(r["replies"]) for r in rows)} verified replies')
        value = {'cpu_us per reply': lambda r: int(r['cpu_ns']) / 1000 / int(r['replies']),
                 'final rss MiB': lambda r: int(r['rss']) / 1048576, 'minor faults': lambda r: int(r['minor'])}
        for name, get in value.items():
            series = {b: [get(by[k + 1, b]) for k in range(rounds)] for b in 'abcd'}
            for b in 'abc':
                diff = [y - x for x, y in zip(series[b], series['d'])]
                low, high = interval(sum(diff[i] for i in d) / rounds for d in draws)
                print(f'  {name:24} d {sum(series["d"]) / rounds:10.3f}  {b} {sum(series[b]) / rounds:10.3f}'
                      f'  change {sum(diff) / rounds:+9.3f} [{low:+.3f}, {high:+.3f}]')
        times = {(b, kind): [] for b in 'abcd' for kind in KINDS}
        for b in 'abcd':
            for k in range(rounds):
                split = {kind: [] for kind in KINDS}
                with gzip.open(directory / f'{path.stem}-{k + 1}-{b}.gz', 'rt') as lines:
                    for kind, _, response in csv.reader(lines):
                        split[kind].append(int(response) / 1000)
                for kind in KINDS:
                    times[b, kind].append(split[kind])
        for kind in KINDS:
            for permille in (500, 990, 999):
                sets = {b: pooled(times[b, kind], permille, [range(rounds)] + draws) for b in 'abcd'}
                for b in 'abc':
                    low, high = interval(y - x for x, y in zip(sets[b][1:], sets['d'][1:]))
                    print(f'  {kind + " p" + str(permille / 10) + " us":24} d {sets["d"][0]:10.1f}  {b} {sets[b][0]:10.1f}'
                          f'  change {sets["d"][0] - sets[b][0]:+9.1f} [{low:+.1f}, {high:+.1f}]')
        report_growth(directory / (path.stem + '-growth.csv'), draws)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('action', choices=('measure', 'report'))
    parser.add_argument('directory', type=Path)
    parser.add_argument('--deposits', type=int, default=128)
    parser.add_argument('--seconds', type=int, default=12)
    parser.add_argument('--warm', type=int, default=2)
    parser.add_argument('--blocks', type=int, default=3)
    parser.add_argument('--groups', type=lambda text: text.split(','), default=['7-10'],
                        help='one or four ranges of four CPUs, as in 0-3,4-7,8-11,12-15')
    args = parser.parse_args()
    if len(args.groups) not in (1, 4):
        parser.error('--groups takes one range or four')
    (measure if args.action == 'measure' else report)(args.directory.resolve(), args)


if __name__ == '__main__':
    main()
