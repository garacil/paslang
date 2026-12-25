#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the four scalar programs and run two balanced series on Linux amd64."""

import argparse
import csv
import hashlib
import os
from pathlib import Path
import platform
import statistics
import subprocess
import time

# Sample input, timed input and SHA-256 of the Benchmarks Game sample output.
CASES = {
    'nbody': (1000, 5000000, '76de83d6d51a74f82828547423f516e7815cfe8cfea6290a2831aa173f806de7'),
    'mandelbrot': (200, 3200, '97610473750700638fc63d13cfa49d339b67c18e7f26b3f9c9acb61e746472d5'),
    'spectralnorm': (100, 2200, 'a95e11fa07f7b196ef488e73f67afbbbc16cf6a2c6de5f8d54ea49821fe604e6'),
    'fasta': (1000, 2500000, '62d1e8d0df7938d2aefda9a37887e0389231ea72c099c29a51afb6edca1bdc73'),
}
COMMANDS = {
    'c': 'gcc -Wall -O3 -march=native -ffp-contract=off -fno-math-errno bench.c -lm -o build/c',
    'rust': 'rustc -C opt-level=3 -C target-cpu=native -o build/rust bench.rs',
    'go': 'go build -o build/go bench.go',
    'paslang': 'paslangc -cpu native -tune native -o build/paslang bench.paslang',
}


def build(directory):
    here = Path(__file__).resolve().parent
    directory.mkdir()
    for ext in ('c', 'rs', 'go', 'paslang'):
        # Exclude only the distribution notice to reproduce the input
        # files and source line numbers of the original measurements.
        source = here / ('bench.' + ext)
        notice, separator, program = source.read_bytes().partition(b'\n')
        if not separator or b'Maintained for paslang by ' not in notice:
            raise SystemExit(f'Expected the distribution notice in {source}')
        (directory / source.name).write_bytes(program)
    os.chdir(directory)
    Path('build').mkdir()
    os.environ.update(GOAMD64='v3', GOEXPERIMENT='nodwarf5', GOMAXPROCS='1')
    for lang, command in COMMANDS.items():
        tool = command.split()[0]
        subprocess.run([tool, 'version' if tool == 'go' else '--version'], check=True)
        print(command, flush=True)
        subprocess.run(command.split(), check=True)
        print(lang, hashlib.sha256((Path('build') / lang).read_bytes()).hexdigest())


def verify():
    for case, (small, full, expected) in CASES.items():
        for size in (small, full):
            reference = None
            for lang in COMMANDS:
                output = subprocess.check_output(['build/' + lang, case, str(size)])
                if reference is None:
                    reference = output
                elif reference != output:
                    raise SystemExit(f'Output mismatch for {lang} on {case} {size}')
            digest = hashlib.sha256(reference).hexdigest()
            if size == small and digest != expected:
                raise SystemExit(f'Reference mismatch for {case} {size}')
            print(case, size, len(reference), digest, flush=True)


def series(name, rounds, writer, stream):
    languages = list(COMMANDS)
    samples = {(c, lang): [] for c in CASES for lang in languages}
    with open(os.devnull, 'wb') as sink:
        for index, shift in enumerate(rounds, 1):
            order = [languages[(shift + i) % 4] for i in (0, 1, 3, 2)]
            for case, (_, size, _) in CASES.items():
                for position, lang in enumerate(order, 1):
                    command = ['build/' + lang, case, str(size)]
                    start = time.perf_counter_ns()
                    subprocess.run(command, check=True, stdout=sink)
                    ms = (time.perf_counter_ns() - start) / 1e6
                    writer.writerow([name, case, size, index, position, lang, ms])
                    samples[case, lang].append(ms)
            stream.flush()
    for (case, lang), values in samples.items():
        print(name, case, lang, 'median ms', statistics.median(values))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path, help='new directory for binaries and times.csv')
    parser.add_argument('--cpu', type=int, required=True, help='logical CPU for all four programs')
    parser.add_argument('--verify-only', action='store_true', help='check output and skip timing')
    args = parser.parse_args()
    if platform.system() != 'Linux' or platform.machine() != 'x86_64':
        parser.error('the original scalar output routine uses Linux amd64 syscall numbers')
    if args.cpu not in os.sched_getaffinity(0):
        parser.error('requested CPU is unavailable')
    build(args.directory)
    os.sched_setaffinity(0, {args.cpu})
    print(platform.platform(), 'CPU', args.cpu, flush=True)
    verify()
    if not args.verify_only:
        with open('times.csv', 'x', newline='') as stream:
            writer = csv.writer(stream, lineterminator='\n')
            writer.writerow(['series', 'case', 'size', 'round', 'position', 'language', 'ms'])
            series('first', range(12), writer, stream)
            series('reverse', reversed(range(12)), writer, stream)


if __name__ == '__main__':
    main()
