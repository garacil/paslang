# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rotate the three native argument scans and validate every measured sample."""
import csv
import os
import statistics
import subprocess
import sys


# Each empty argument separates two commands after known options and values
# have been consumed. Five unknown options and two extra paths per block.
args = ['a.paslang', '', '-zzz', '', '-O3', '', '-cpuu', '', 'a.paslang', '-checkptrs',
        '', '-d', '', 'a.paslang', 'b.paslang', '', 'b.paslang', 'a.paslang', '', './-app.paslang', '']
clients = ['paslang', 'rust', 'go']
samples = {name: [] for name in clients}
writer = csv.writer(sys.stdout)
writer.writerow(['round', 'client', 'tokens', 'score', 'ns'])
env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
for i in range(-1, 15):
    turn = i % len(clients)
    for client in clients[turn:] + clients[:turn]:
        length, value, ns = map(int, subprocess.check_output(
            ['./' + client + '-amd64', *args], timeout=30, env=env).split())
        if length != len(args) or value != 9000000 or ns <= 0:
            raise RuntimeError((client, length, value, ns))
        if i >= 0:
            writer.writerow([i, client, length, value, ns])
            samples[client].append(ns)

for client, times in samples.items():
    q1, median, q3 = statistics.quantiles(times, n=4, method='inclusive')
    print(client, 'p25/p50/p75 (ms)', *(round(t / 1e6, 3) for t in (q1, median, q3)),
          file=sys.stderr)
