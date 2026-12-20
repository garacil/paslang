# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

"""Measure the three built workloads with the Linux wait4 launcher."""
import argparse
import csv
import itertools
import os
from pathlib import Path
import statistics
import subprocess

LENGTHS = (4095, 4096, 8191, 8192, 16387, 65539, 17, 197)
LANGUAGES = ('paslang', 'go', 'rust')
MODES = ('fresh', 'reuse', 'alias')


def checksum(batches, shape):
    count = 64 * batches
    total = 0
    for i in range(count):
        size = 69 if shape == 'short' else LENGTHS[i % len(LENGTHS)]
        letter = 65 + i % 26
        total = (total * 31 + size * 257 + letter * (17 + 7 + 1)) & 0x7fffffff
    return f'{count} {total}\n'.encode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path, help='directory containing launch, paslang, go and rust executables')
    parser.add_argument('--cpu', type=int, required=True, help='logical CPU for the comparison')
    parser.add_argument('--previous', type=Path, help='include this earlier Paslang binary in each round')
    parser.add_argument('--reverse', action='store_true', help='start with the opposite launch order')
    args = parser.parse_args()
    folder = args.directory.resolve()
    os.sched_setaffinity(0, {args.cpu})
    env = dict(os.environ, PASLANG_MAXPROCS='1', GOMAXPROCS='1')
    programs = {language: folder / language for language in LANGUAGES}
    if args.previous:
        programs['previous'] = args.previous.resolve()
    combinations = list(itertools.product(programs, MODES))
    if args.reverse:
        combinations.reverse()
    # With a baseline, cover each launch position twice in each direction.
    rounds = 4 * len(combinations) if args.previous else 27
    with (folder / 'samples.csv').open('x') as raw, (folder / 'medians.csv').open('x') as summary:
        samples = csv.writer(raw)
        medians = csv.writer(summary)
        samples.writerow(('shape', 'batches', 'language', 'mode', 'round', 'position',
                          'nanoseconds', 'minor_faults', 'major_faults', 'peak_kib', 'status', 'output'))
        medians.writerow(('shape', 'batches', 'language', 'mode', 'samples', 'q1_ms', 'median_ms',
                          'q3_ms', 'median_minor_faults', 'max_major_faults', 'median_peak_kib'))
        for shape, batches in itertools.product(('short', 'long'), (4, 64)):
            expected = checksum(batches, shape)
            observed = {key: [] for key in combinations}
            for repeat in range(-2, rounds):
                order = combinations if (repeat // len(combinations)) % 2 == 0 else combinations[::-1]
                pos = repeat % len(order)
                for index, (language, mode) in enumerate(order[pos:] + order[:pos]):
                    command = [folder / 'launch', programs[language], mode, str(batches), shape]
                    child = subprocess.run(command, env=env, capture_output=True, check=True, timeout=15)
                    if child.stdout != expected:
                        raise ValueError(f'{command} returned {child.stdout!r}, expected {expected!r}')
                    elapsed, minor, major, peak = map(int, child.stderr.split())
                    if repeat >= 0:
                        observed[language, mode].append((elapsed, minor, major, peak))
                        samples.writerow((shape, batches, language, mode, repeat, index, elapsed, minor, major, peak,
                                          child.returncode, child.stdout.decode().strip()))
                raw.flush()
            for language, mode in combinations:
                times, minor, major, peaks = zip(*observed[language, mode])
                quartiles = [f'{t / 1e6:.3f}' for t in statistics.quantiles(times, n=4)]
                values = (shape, batches, language, mode, len(times), *quartiles,
                          statistics.median(minor), max(major), statistics.median(peaks))
                medians.writerow(values)
                print(*values, flush=True)


if __name__ == '__main__':
    main()
