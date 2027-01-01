#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""One P. Count native threads, idle CPU and unrelated work while parked."""
import csv
import os
from pathlib import Path
import runpy
import select
import statistics
import subprocess
import sys
import time

usage = runpy.run_path(str(Path(__file__).with_name('measure.py')))['usage']
out = csv.writer(sys.stdout, lineterminator='\n')
out.writerow(('round', 'waiters', 'threads', 'idle_ns', 'cpu_ns', 'work_p50_ns', 'work_p99_ns'))
for i in range(6):
    for n in ((0, 1, 64, 256) if i % 2 == 0 else (256, 64, 1, 0)):
        with subprocess.Popen([sys.argv[1], str(n)], env=dict(os.environ, PASLANG_MAXPROCS='1'),
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
            try:
                if not select.select([p.stdout], [], [], 10)[0] or p.stdout.readline() != b'ready\n':
                    raise RuntimeError('startup')
                time.sleep(.05)
                threads, cpu0 = usage(p.pid)
                t0 = time.monotonic_ns()
                time.sleep(.5)
                elapsed = time.monotonic_ns() - t0
                after, cpu1 = usage(p.pid)
                if after != threads or cpu1 < cpu0:
                    raise RuntimeError('unstable task count')
                samples = sorted(map(int, p.communicate(b'go\n', timeout=10)[0].split()))
                if p.returncode or len(samples) != 100:
                    raise RuntimeError((p.args, p.returncode))
                out.writerow((i+1, n, threads, elapsed, cpu1-cpu0,
                              statistics.median(samples), samples[98]))
                sys.stdout.flush()
            finally:
                if p.poll() is None:
                    p.kill()
