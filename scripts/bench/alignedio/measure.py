# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rotate clients, check every checksum and collect Linux peak RSS in KiB."""
import argparse
import csv
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile


def sample(client, mode, path):
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    with subprocess.Popen(['./' + client + '-amd64', mode, path], env=env,
                          stdout=subprocess.PIPE) as proc:
        pid = os.pidfd_open(proc.pid)
        try:
            if not select.select([pid], [], [], 30)[0]:
                proc.kill()
                raise TimeoutError((client, mode))
            _, status, usage = os.wait4(proc.pid, 0)
            proc.returncode = os.waitstatus_to_exitcode(status)
        finally:
            os.close(pid)
        if proc.returncode:
            raise RuntimeError((client, mode, proc.returncode))
        total, setup, ns = map(int, proc.stdout.read().split())
    count = 131072 if mode in ('read', 'raw') else 16384
    if mode in ('direct', 'raw-direct'):
        count = 4096
    expected = count * 255 // 2
    if total != expected or ns <= 0 or (setup > 0) != (mode == 'prefault'):
        raise RuntimeError((client, mode, total, setup, ns))
    return count, total, setup, ns, usage.ru_maxrss


parser = argparse.ArgumentParser()
parser.add_argument('rounds', nargs='?', type=int, default=16)
parser.add_argument('--direct', action='store_true', help='also test O_DIRECT on a supporting disk')
args = parser.parse_args()
writer = csv.writer(sys.stdout)
writer.writerow(['round', 'client', 'mode', 'count', 'sum', 'setup_ns', 'ns', 'peak_kib'])
with tempfile.TemporaryDirectory(dir='.') as work:
    fixture = Path(work) / 'data'
    fixture.write_bytes(bytes((i * 29 + 17) & 255 for i in range(256)) * 4096)
    modes = ['read', 'touch', 'prefault']
    if args.direct:
        modes.append('direct')
    for mode in modes:
        clients = [('paslang', mode), ('rust', mode), ('go', mode)]
        if mode == 'read':
            clients.append(('paslang', 'raw'))
        if mode == 'direct':
            clients.append(('paslang', 'raw-direct'))
        for i in range(-1, args.rounds):
            turn = i % len(clients)
            for lang, command in clients[turn:] + clients[:turn]:
                row = sample(lang, command, fixture)
                if i >= 0:
                    writer.writerow([i, lang, command, *row])
