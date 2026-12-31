#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare Paslang builds of the mailbox with their code at several places.

build DIRECTORY NAME PROGRAM   link PROGRAM again at eight placements
run DIRECTORY ROUNDS NAME...   run all of them in balanced rounds
report DIRECTORY NAME...       compare the last build with each of the others

PROGRAM keeps its PROGRAM.s and PROGRAM.link beside it. Dead bytes before
the code of the program move it, and the units linked behind it.
"""
import csv
import os
from pathlib import Path
import random
import re
import statistics
import subprocess
import sys

import run

PADS = (0, 448, 960, 1472, 1984, 2496, 3008, 3520)
METRICS = (('ns', 1e6), ('cpu_us', 1e3), ('peak_kib', 1), ('minor', 1), ('p99_ns', 1e3), ('p999_ns', 1e3))


def build(directory, name, program):
    program = Path(program).resolve()
    text = Path(f'{program}.s').read_text()
    link = Path(f'{program}.link').read_text()
    first = re.search(r'^\.section \.text\.p_f\.0_7_sendall.*\n', text, re.M)
    if not first or text.count('\nrt_sysmon:') != 1:
        raise ValueError('not the assembly of the mailbox')
    for k, pad in enumerate(PADS):
        out = directory / f'{name}.{k}'
        # The relocation keeps the unused section from --gc-sections.
        moved = text if not pad else (
            text[:first.start()] + '.section .text.placement,"ax",@progbits\n.globl placement\nplacement:\n'
            f'  .fill {pad}, 1, 0xcc\n' + text[first.start():]).replace(
            '\nrt_sysmon:', '\n  .reloc ., R_X86_64_NONE, placement\nrt_sysmon:')
        subprocess.run(['as', '-o', f'{out}.o'], input=moved.encode(), check=True)
        lines = [{f'{program}.o': f'{out}.o', str(program): str(out)}.get(x, x) for x in link.splitlines()]
        if f'{out}.o' not in lines or str(out) not in lines:
            raise ValueError('unexpected linker arguments')
        Path(f'{out}.link').write_text('\n'.join(lines) + '\n')
        subprocess.run(['ld', f'@{out}.link'], check=True)
        os.unlink(f'{out}.o')


def measure(directory, rounds, names):
    builds = [f'{name}.{k}' for name in names for k in range(len(PADS))]
    if len(os.sched_getaffinity(0)) != 3 or rounds <= 0 or rounds % (2 * len(builds)):
        raise ValueError(f'select three CPUs and a multiple of {2 * len(builds)} rounds')
    env = dict(os.environ, PASLANG_MAXPROCS='3')
    checksum = str(run.expected()).encode()
    order = random.Random(909)
    with (directory / 'placements.csv').open('x') as out:
        rows = csv.writer(out, lineterminator='\n')
        rows.writerow('round position build ns cpu_us peak_kib minor p99_ns p999_ns'.split())
        for i in range(rounds):
            if i % (2 * len(builds)) == 0:
                base = builds[:]
                order.shuffle(base)
            turn = i % (2 * len(builds)) // 2
            this = base[turn:] + base[:turn]
            for j, name in enumerate(this[::-1] if i % 2 else this):
                before = run.cpu_us()
                got = subprocess.run([directory / 'launch', directory / name],
                                     env=env, capture_output=True, timeout=60, check=True)
                cpu = run.cpu_us() - before
                result, *lines = got.stdout.splitlines()
                if result != checksum or len(lines) != 2048:
                    raise ValueError(f'{name} returned {result!r} and {len(lines)} latencies')
                times = sorted(map(int, lines))
                ns, minor, _, peak = map(int, got.stderr.split())
                rows.writerow([i, j, name, ns, cpu, peak, minor, times[2027], times[2045]])
            out.flush()


def report(directory, names):
    with (directory / 'placements.csv').open() as source:
        rows = list(csv.DictReader(source))
    value = {(r['build'], int(r['round'])): r for r in rows}
    rounds, places = sorted({int(r['round']) for r in rows}), range(len(PADS))
    for name in names:
        ns = [int(value[f'{name}.{k}', i]['ns']) for k in places for i in rounds]
        print(f'{name}: {len(ns)} launches, {sum(x > 7e8 for x in ns)} over 0.7 s, '
              f'{sum(x > 15e8 for x in ns)} over 1.5 s, slowest {max(ns) / 1e6:.1f} ms')
    new = names[-1]
    for metric, unit in METRICS:
        for old in names[:-1]:
            diff = [[(int(value[f'{new}.{k}', i][metric]) - int(value[f'{old}.{k}', i][metric])) / unit
                     for i in rounds] for k in places]
            # Placements and rounds are both samples, so resample both.
            pick = random.Random(909)
            medians = []
            for _ in range(2000):
                some = pick.choices(range(len(rounds)), k=len(rounds))
                medians.append(statistics.median(
                    [row[i] for row in pick.choices(diff, k=len(diff)) for i in some]))
            medians.sort()
            print(f'{metric} {new} - {old}: {statistics.median(sum(diff, [])):+.3f} '
                  f'[{medians[49]:+.3f}, {medians[1949]:+.3f}] by placement '
                  + ' '.join(f'{statistics.median(row):+.2f}' for row in diff))


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    command, directory, *rest = sys.argv[1:]
    directory = Path(directory).resolve()
    if command == 'build' and len(rest) == 2:
        build(directory, *rest)
    elif command == 'run' and len(rest) > 1:
        measure(directory, int(rest[0]), rest[1:])
    elif command == 'report' and len(rest) > 1:
        report(directory, rest)
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main()
