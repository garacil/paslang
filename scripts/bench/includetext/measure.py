# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rotate the three native consumers and validate every measured sample."""
import argparse
import csv
import os
import statistics
import subprocess
import sys
import time


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--process', action='store_true',
                    help='also time the complete child process from the driver')
process = parser.parse_args().process
clients = ['paslang', 'rust', 'go']
fields = ['ns', 'process_ns'] if process else ['ns']
samples = {(field, name): [] for field in fields for name in clients}
writer = csv.writer(sys.stdout)
writer.writerow(['round', 'client', 'length', 'hash', *fields])
env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
for i in range(-1, 15):
    turn = i % len(clients)
    for client in clients[turn:] + clients[:turn]:
        command = ['./' + client + '-amd64']
        if process:
            start = time.perf_counter_ns()
        output = subprocess.check_output(command, timeout=30, env=env)
        if process:
            elapsed = time.perf_counter_ns() - start
        length, value, ns = map(int, output.split())
        if length != 128000 or value != 17574021580920511269 or ns <= 0 or (process and elapsed < ns):
            raise RuntimeError((client, length, value, ns))
        if i >= 0:
            values = [ns, elapsed] if process else [ns]
            writer.writerow([i, client, length, value, *values])
            for field, t in zip(fields, values):
                samples[field, client].append(t)

for (field, client), times in samples.items():
    q1, median, q3 = statistics.quantiles(times, n=4, method='inclusive')
    if process:
        print(field, end=' ', file=sys.stderr)
    print(client, 'p25/p50/p75 (ms)', *(round(t / 1e6, 3) for t in (q1, median, q3)),
          file=sys.stderr)
