#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# GPL version 3 or later; see COPYING. No warranty.
"""P734: the collector's walk of a stack looks a return address up
through the pairs of its worker, and asks ahead for the frames of a
recursion.

In the heap unit's assembly of each machine: ScanStack calls MapOf and
never MapFind, the search of the whole table of descriptors; MapOf is
the one that calls MapFind; and ScanStack and ScanFrame each hold a
prefetch (prefetcht0 on amd64, prfm pldl1keep on arm64): the link of a
frame above and the words its map names. In 1.3.125 ScanStack called
MapFind for every frame and asked for nothing, and a walk of frames of
448 bytes waited some 180 ns a frame for memory.

usage: check_gc_walk.py pasheap.s [pasheap.s ...]
  the heap unit's assembly for each machine (build/pasheap.s, build/a64/pasheap.s)
"""
from pathlib import Path
import re
import runpy
import sys

procedure_symbol = runpy.run_path(str(Path(__file__).with_name('asm_symbols.py')))['procedure_symbol']
# a call or a jump to a routine, on amd64 and on arm64
BRANCH = re.compile(r'^\s*(?:call|jmp|bl|b)\s+(p_f\.[A-Za-z0-9_.]+)\s*$')
# a read prefetch into every level of the cache, on amd64 and on arm64
ASK = re.compile(r'^\s*(?:prefetcht0\s|prfm\s+pldl1keep\s*,)')


def routines(text):
    """{symbol: ([routines it branches to], prefetches it holds)}"""
    found = {}
    current = None
    for line in text.splitlines():
        if line.startswith('p_f.') and line.endswith(':'):
            current = line[:-1]
            found[current] = [[], 0]
        elif current is not None:
            m = BRANCH.match(line)
            if m:
                found[current][0].append(m[1])
            elif ASK.match(line):
                found[current][1] += 1
    return found


def check(path):
    found = routines(Path(path).read_text())
    name = {n: procedure_symbol('pasheap', n) for n in ('ScanStack', 'ScanFrame', 'MapOf', 'MapFind')}
    if name['ScanStack'] not in found or name['MapFind'] not in found:
        sys.exit(f'check_gc_walk: {path}: not the heap unit\'s assembly')
    if name['MapOf'] not in found:
        sys.exit(f'check_gc_walk: {path}: no routine MapOf: the walk keeps no pairs')
    if name['MapOf'] not in found[name['ScanStack']][0]:
        sys.exit(f'check_gc_walk: {path}: ScanStack does not call MapOf')
    if name['MapFind'] in found[name['ScanStack']][0]:
        sys.exit(f'check_gc_walk: {path}: ScanStack searches the table of descriptors itself (MapFind)')
    if name['MapFind'] not in found[name['MapOf']][0]:
        sys.exit(f'check_gc_walk: {path}: MapOf does not call MapFind')
    for n in ('ScanStack', 'ScanFrame'):
        if found[name[n]][1] < 1:
            sys.exit(f'check_gc_walk: {path}: {n} asks for nothing ahead (no prefetch)')
    return found[name['ScanStack']][1] + found[name['ScanFrame']][1]


if len(sys.argv) < 2:
    sys.exit(__doc__)
counts = [check(p) for p in sys.argv[1:]]
print('ok gc walk (%s)' % ', '.join(f'{p}: {n} prefetches' for p, n in zip(sys.argv[1:], counts)))
