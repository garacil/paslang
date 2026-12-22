# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build controls from the three consumers or time four prebuilt images."""
import argparse
import csv
import itertools
import os
from pathlib import Path
import random
import statistics
import subprocess
import sys
import time

# Bytes consumed per pass, starting offset, passes, factor, expected result.
CASES = {
    'original': (128000, 0, 256, 1099511628211, 17574021580920511269),
    'short': (4093, 3, 521, 257, 7510914405489699943),
    'long': (65537, 15, 512, 16777619, 10237882721293337381),
}
CLIENTS = ('previous', 'paslang', 'go', 'rust')


def prepare():
    src = Path(__file__).resolve().parent
    for name in ('short', 'long'):
        size, skip, passes, factor, _ = CASES[name]
        folder = Path(name)
        folder.mkdir()
        data = bytes(65 + (j * 17 + j // 9) % 26 for j in range(size + skip))
        (folder / 'payload.txt').write_bytes(data)
        for ext, before, after in [('paslang', 'i := 1', f'i := {skip + 1}'),
                                   ('rs', 'TEXT.as_bytes()', f'&TEXT.as_bytes()[{skip}..]'),
                                   ('go', 'i := 0', f'i := {skip}')]:
            source = 'consume.' + ext
            text = (src / source).read_text()
            for old, new in [(before, after), ('256', str(passes)), ('1099511628211', str(factor))]:
                if text.count(old) != 1:
                    raise ValueError(f'expected one {old} in {source}')
                text = text.replace(old, new)
            (folder / source).write_text(text)


def compare():
    if len(os.sched_getaffinity(0)) != 1:
        raise SystemExit('pin the driver to one CPU with taskset')
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    orders = list(itertools.permutations(CLIENTS))
    random.Random(872).shuffle(orders)
    out = csv.writer(sys.stdout, lineterminator='\n')
    out.writerow(['case', 'series', 'round', 'slot', 'client', 'length', 'hash', 'ns', 'process_ns'])
    for name, (size, skip, _, _, checksum) in CASES.items():
        for series in ('forward', 'reverse'):
            runs = orders if series == 'forward' else [order[::-1] for order in reversed(orders)]
            times = {key: [] for key in CLIENTS}
            for index, order in enumerate(runs[-2:] + runs, -2):
                for slot, client in enumerate(order):
                    command = [Path(name) / (client + '-amd64')]
                    start = time.perf_counter_ns()
                    result = subprocess.check_output(command, timeout=30, env=env)
                    elapsed = time.perf_counter_ns() - start
                    length, value, ns = map(int, result.split())
                    if length != size + skip or value != checksum or not 0 < ns < elapsed:
                        raise ValueError((command, result, elapsed))
                    out.writerow([name, series, index, slot, client, length, value, ns, elapsed])
                    if index >= 0:
                        times[client].append((ns, elapsed))
            for client, samples in times.items():
                for label, column in zip(('loop', 'process'), zip(*samples)):
                    q = statistics.quantiles(column, n=4, method='inclusive')
                    print(name, series, client, label, *(f'{t/1e6:.3f}' for t in q), file=sys.stderr)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--prepare', action='store_true', help='write the two extra inputs and sources')
    if parser.parse_args().prepare:
        prepare()
    else:
        compare()
