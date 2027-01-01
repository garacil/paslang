#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise the poller, counter and ticket protocol without a GPU."""
import mmap
import os
import runpy
import signal
import subprocess
import sys
import tempfile
import time
from contextlib import ExitStack
from pathlib import Path

fixture = runpy.run_path('scripts/check_memfd.py')
worker, line, resume, finish = (fixture[k] for k in ('worker', 'line', 'resume', 'finish'))


def local(cmd, stress):
    with worker(cmd, 'local', stress=stress) as p:
        line(p, b'parked')
        root = Path('/proc') / str(p.pid)
        threads = len(list((root / 'task').iterdir()))
        if threads >= 32:
            raise RuntimeError(('64 parked routines', threads))
        os.kill(p.pid, signal.SIGUSR1)
        resume(p)
        finish(p)


def pair(cmd, mode, stress=False):
    with ExitStack() as stack:
        def owned(fd):
            stack.callback(os.close, fd)
            return fd

        mem = owned(os.memfd_create('notify'))
        os.ftruncate(mem, 4096)
        slots = 8 if mode == 'pair' else 0
        events = [owned(os.eventfd(0, os.EFD_NONBLOCK | os.EFD_CLOEXEC))
                  for _ in range(slots * 2 or 1 + (mode == 'spin'))]
        args = list(map(str, events))
        if slots:
            args.insert(0, str(slots))

        def launch(role, address, side):
            return stack.enter_context(worker(cmd, role, str(mem), str(address), str(side),
                                              *args, fds=[mem, *events], stress=stress))

        a = launch(mode, 0, 0)
        first = int(line(a))
        b = launch('post' if mode == 'race' else mode, first, 1)
        if int(line(b)) == first:
            raise RuntimeError('same virtual address')
        resume(a)
        if mode == 'lost':
            with mmap.mmap(mem, 4096) as page:
                end = time.monotonic() + 5
                while not page[3] & 128:
                    if time.monotonic() >= end:
                        raise TimeoutError('no parked waiter')
                    time.sleep(.0001)
                b.kill()
                if b.wait(timeout=5) != -signal.SIGKILL:
                    raise RuntimeError('peer did not exit')
                # A stale count must not turn a dead peer into a reply.
                os.eventfd_write(events[0], 19)
        else:
            resume(b)
            finish(b)
        finish(a)


def main():
    cc, units, target, *runner = sys.argv[1:]
    with tempfile.TemporaryDirectory(dir=units) as tmp:
        for cpu in ('base', 'native' if target == 'amd64' else 'max'):
            binary = Path(tmp) / 'notify'
            subprocess.run([cc, '-target', target, '-cpu', cpu, '-Fu', units,
                            '-o', binary, 'testdata/shmnotify.paslang'], check=True, timeout=30)
            cmd = [*runner, binary]
            for stress in (False, True):
                local(cmd, stress)
                pair(cmd, 'pair', stress)
            pair(cmd, 'spin')
            pair(cmd, 'race')
            pair(cmd, 'lost')
            print('ok notifications', target, cpu, flush=True)


if __name__ == '__main__':
    main()
