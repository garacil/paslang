# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare the timed part of two counted loops on one logical CPU."""
import argparse
import os
from pathlib import Path
import re
from statistics import median
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path)
    parser.add_argument('--cpu', type=int, default=min(os.sched_getaffinity(0)))
    parser.add_argument('--rounds', type=int, default=16)
    args = parser.parse_args()
    if args.rounds < 1:
        parser.error('at least one measured round is required')
    os.sched_setaffinity(0, {args.cpu})
    tools = ['paslang', 'go', 'rust']
    expected = {'xor': 2000000001, 'carry': 2147483648}
    times = {(case, tool): [] for case in expected for tool in tools}
    for i in range(-1, args.rounds):
        start = i % len(tools)
        for case in list(expected)[::1 if i % 2 else -1]:
            for tool in tools[start:] + tools[:start]:
                binary = args.folder.resolve() / tool / case
                line = subprocess.check_output([binary], text=True, timeout=120)
                match = re.fullmatch(rf'x {expected[case]} ns (\d+)\n', line)
                if not match:
                    raise ValueError(f'{binary} produced {line!r}')
                if i >= 0:
                    times[case, tool].append(int(match[1]) / 1e6)
    for (case, tool), samples in times.items():
        print(f'{case} {tool} median {median(samples):.3f} ms',
              ' '.join(f'{v:.3f}' for v in samples))


if __name__ == '__main__':
    main()
