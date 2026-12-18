# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rotate the four native argument scans and validate every measured sample."""
import csv
import os
import statistics
import subprocess
import sys


# Each empty argument separates two commands after known options and values
# have been consumed. Five unknown options and two extra paths per block.
args = ['a.paslang', '', '-zzz', '', '-O3', '', '-cpuu', '', 'a.paslang', '-checkptrs',
        '', '-d', '', 'a.paslang', 'b.paslang', '', 'b.paslang', 'a.paslang', '', './-app.paslang', '']
cases = {
    'mixed': args,
    'grouped': ['-a', '-b', '-c', '-d', '-e', '-f', '-g', '', *'abcdefg'] + [''] * 9,
    'odd': ['x', 'y', '', 'a', '-x', 'b', '', '', '-x', '-y', 'a', 'b', 'c', '', '-', 'd', 'e'],
}
clients = ['paslang', 'rust', 'indexed', 'go']
env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
writer = csv.writer(sys.stdout)
writer.writerow(['case', 'round', 'client', 'tokens', 'score', 'ns'])


def expected(tokens):
    score, seen = 0, False
    for token in tokens:
        if not token:
            seen = False
        elif token.startswith('-'):
            score += 1
        else:
            score += 2 * seen
            seen = True
    return score * 1000000


rounds = int(os.environ.get('ROUNDS', '20'))
if rounds < 16 or rounds % len(clients):
    raise ValueError('ROUNDS must be a multiple of four and at least 16')
if expected(args) != 9000000:
    raise ValueError('the original mixed input changed')

for name, tokens in cases.items():
    samples = {client: [] for client in clients}
    goal = expected(tokens)
    for i in range(-1, rounds):
        turn = i % len(clients)
        for client in clients[turn:] + clients[:turn]:
            length, value, ns = map(int, subprocess.check_output(
                ['./' + client + '-amd64', *tokens], timeout=30, env=env).split())
            if length != len(tokens) or value != goal or ns <= 0:
                raise RuntimeError((name, client, length, value, ns))
            if i >= 0:
                writer.writerow([name, i, client, length, value, ns])
                samples[client].append(ns)
    for client, times in samples.items():
        q = statistics.quantiles(times, n=4, method='inclusive')
        print(name, client, 'p25/p50/p75 (ms)', *(round(t / 1e6, 3) for t in q),
              file=sys.stderr)
