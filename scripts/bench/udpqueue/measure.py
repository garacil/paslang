#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Time the UDP loopback programs on one available logical CPU."""
import csv
import itertools
import os
from pathlib import Path
import statistics
import subprocess
import sys
import time


def main():
    directory = Path(sys.argv[1]).resolve()
    os.sched_setaffinity(0, {int(sys.argv[2])})
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    samples = {lang: [] for lang in ('pas', 'go', 'rust')}
    writer = csv.writer(sys.stdout)
    writer.writerow(['language', 'elapsed_ms'])
    expected = f'{8192*(4096+130)+8192*8191//2} 8192\n'.encode()
    for block in range(6):
        for order in itertools.permutations(samples):
            for lang in order:
                start = time.perf_counter_ns()
                result = subprocess.run([directory / lang], stdout=subprocess.PIPE,
                                        env=env, check=True)
                elapsed = (time.perf_counter_ns() - start) / 1e6
                if result.stdout != expected:
                    raise ValueError((lang, result.stdout))
                if block:
                    samples[lang].append(elapsed)
                    writer.writerow([lang, elapsed])
    for lang, values in samples.items():
        print(lang, 'median ms', statistics.median(values), file=sys.stderr)


if __name__ == '__main__':
    main()
