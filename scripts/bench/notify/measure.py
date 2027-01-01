#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Two processes, one slot. Compare the same 188 exchanges per token."""
import argparse
import csv
import itertools
import mmap
import os
import select
import statistics
import struct
import subprocess
import sys
import time
from contextlib import ExitStack
from pathlib import Path

LANGS = ('paslang', 'go', 'rust', 'c')
WARM = 4
FIELDS = ('round', 'mode', 'lang', 'tokens', 'token_ns', 'p50_ns', 'p95_ns', 'p99_ns',
          'max_ns', 'threads_rx', 'idle_ns', 'cpu_ns')


def usage(pid):
    ticks = []
    for path in (Path('/proc') / str(pid) / 'task').glob('*/schedstat'):
        try:
            ticks.append(int(path.read_text().split()[0]))
        except FileNotFoundError:
            pass
    if not ticks:
        raise RuntimeError('missing task statistics')
    return len(ticks), sum(ticks)


def stop(p):
    if p.poll() is None:
        p.kill()
    p.wait(timeout=5)


def run(cmd, cpus, mode, tokens, idle=0, control=False):
    with ExitStack() as stack:
        def own(fd):
            stack.callback(os.close, fd)
            return fd

        mem = own(os.memfd_create('notify-bench'))
        events = [own(os.eventfd(0, os.EFD_NONBLOCK | os.EFD_CLOEXEC)) for _ in range(2)]
        total = tokens + WARM
        length = 4096 + total * 189 * 8
        os.ftruncate(mem, length)
        page = stack.enter_context(mmap.mmap(mem, length, access=mmap.ACCESS_WRITE))
        page[:] = bytes(length)
        env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
        peers = []
        for side in range(2):
            prefix = ['taskset', '-c', str(cpus[side])] if cpus else []
            spins = (2000, 4000)[side] if mode == 'spin' else 0
            args = [side, mem, events[side], events[1 - side], total, spins, int(control)]
            p = subprocess.Popen([*prefix, *cmd[side], *map(str, args)], env=env,
                                 pass_fds=(mem, *events), stdin=subprocess.PIPE,
                                 stdout=subprocess.PIPE)
            stack.callback(stop, p)
            peers.append(p)
            if not select.select([p.stdout], [], [], 10)[0] or p.stdout.readline() != b'ready\n':
                raise RuntimeError(('startup', p.args, p.poll()))
        caller, helper = peers
        threads = wall = cpu = 0
        if idle:
            time.sleep(.02)
            threads, cpu0 = usage(helper.pid)
            start = time.monotonic_ns()
            time.sleep(idle)
            wall = time.monotonic_ns() - start
            after, cpu1 = usage(helper.pid)
            if after != threads or cpu1 < cpu0:
                raise RuntimeError('unstable task count')
            cpu = cpu1 - cpu0
        caller.stdin.write(b'go\n')
        caller.stdin.flush()
        for p in peers:
            if p.wait(timeout=35) != 0:
                raise RuntimeError((p.args, p.returncode))
        n = total * 188
        if struct.unpack_from('<4q', page) != (n, n, n, n * 7):
            raise RuntimeError('wrong final publication')
        times = struct.unpack_from(f'<{total}q', page, 4096)[WARM:]
        trips = sorted(struct.unpack_from(f'<{n}q', page, 4096 + 8 * total)[WARM * 188:])
        if min(times) <= 0 or trips[0] <= 0:
            raise RuntimeError('invalid sample')
        tail = [trips[(len(trips) * q - 1) // 100] for q in (50, 95, 99, 100)]
        return [tokens, statistics.median(times), *tail, threads, wall, cpu]


def report(path):
    with path.open() as f:
        rows = list(csv.DictReader(f))
    out = csv.writer(sys.stdout, lineterminator='\n')
    out.writerow(['mode', 'lang', 'rounds', *FIELDS[4:10], 'idle_pct'])
    for mode in ('park', 'spin'):
        for lang in (*LANGS, 'control'):
            group = [r for r in rows if r['lang'] == lang and r['mode'] == mode]
            if not group:
                continue
            med = [statistics.median(float(r[f]) for r in group) for f in FIELDS[4:10]]
            pct = [100 * float(r['cpu_ns']) / float(r['idle_ns']) for r in group
                   if float(r['idle_ns'])]
            out.writerow([mode, lang, len(group), *med, round(statistics.median(pct), 4) if pct else ''])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('directory', nargs='?', type=Path)
    parser.add_argument('--report', type=Path)
    parser.add_argument('--cpus', nargs=2, type=int, default=[8, 9])
    parser.add_argument('--tokens', type=int, default=64)
    parser.add_argument('--rounds', type=int, default=24)
    parser.add_argument('--idle', type=float, default=.25)
    opt = parser.parse_args()
    if opt.report:
        return report(opt.report)
    if not opt.directory or not 1 <= opt.tokens <= 9996 or opt.rounds < 1:
        parser.error('specify the directory, positive rounds and 1..9996 tokens')
    writer = csv.writer(sys.stdout, lineterminator='\n')
    writer.writerow(FIELDS)
    orders = list(itertools.permutations(LANGS))
    for i in range(opt.rounds):
        for mode in (('spin', 'park') if i % 2 else ('park', 'spin')):
            order = list(orders[(i * 7) % len(orders)])
            if mode == 'spin':
                order.insert(i % 5, 'control')
            for lang in order:
                control = lang == 'control'
                names = ['paslang-native', 'helper'] if control else [lang + '-native'] * 2
                cmd = [[opt.directory / name] for name in names]
                result = run(cmd, opt.cpus, mode, opt.tokens, opt.idle, control)
                writer.writerow([i + 1, mode, lang, *result])
                sys.stdout.flush()


if __name__ == '__main__':
    main()
