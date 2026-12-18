# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rotate the three native consumers and validate every measured sample."""
import csv
import os
import statistics
import subprocess
import sys


clients = ['paslang', 'rust', 'go']
samples = {name: [] for name in clients}
writer = csv.writer(sys.stdout)
writer.writerow(['round', 'client', 'length', 'hash', 'ns'])
env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
for i in range(-1, 15):
    turn = i % len(clients)
    for client in clients[turn:] + clients[:turn]:
        length, value, ns = map(int, subprocess.check_output(
            ['./' + client + '-amd64'], timeout=30, env=env).split())
        if length != 128000 or value != 17574021580920511269 or ns <= 0:
            raise RuntimeError((client, length, value, ns))
        if i >= 0:
            writer.writerow([i, client, length, value, ns])
            samples[client].append(ns)

for client, times in samples.items():
    q1, median, q3 = statistics.quantiles(times, n=4, method='inclusive')
    print(client, 'p25/p50/p75 (ms)', *(round(t / 1e6, 3) for t in (q1, median, q3)),
          file=sys.stderr)
