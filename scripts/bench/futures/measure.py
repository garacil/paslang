# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""One native CPU, a fresh process for each timed sample."""
import csv
import os
import subprocess
import sys


def work(x):
    for j in range(1, 33):
        x = (x * 33 + j) & 65535
    return x


expected = sum(map(work, range(1, 2049)))
writer = csv.writer(sys.stdout)
writer.writerow(['round', 'client', 'mode', 'count', 'result', 'ns'])
env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
for mode, control, answer in [('future', 'channel', expected), ('timer', 'sleep', 32)]:
    clients = [('paslang', mode), ('paslang', control), ('rust', mode), ('go', mode)]
    for i in range(-1, 12):
        turn = i % len(clients)
        for client, command in clients[turn:] + clients[:turn]:
            total, ns = map(int, subprocess.check_output(
                ['./' + client + '-amd64', command], timeout=30, env=env).split())
            if total != answer or ns <= 0:
                raise RuntimeError((mode, client, total, ns))
            if i >= 0:
                writer.writerow([i, client, command, 2048 if mode == 'future' else 32, total, ns])
