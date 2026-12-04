#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# GPL version 3 or later; see COPYING. No warranty.
"""P726: the collector finds the span of a word, and sends a pointer into
an old span away during a young collection, where it reads the word.

TraceSpan, MarkPtr and MarkWord of pasheap go in place: no routine of the
unit calls them, and the routines that read words (ScanRange, ScanTiled,
ScanObj, ScanFrame) call MarkIn, the rest of the marking, themselves. In
1.3.120 each word of a dirty page cost a call of MarkPtr and one of
TraceSpan to learn that it pointed to an old object.

usage: check_gc_mark_inplace.py pasheap.s [pasheap.s ...]
  the heap unit's assembly for each machine (build/pasheap.s, build/a64/pasheap.s)
"""
from pathlib import Path
import re
import runpy
import sys

procedure_symbol = runpy.run_path(str(Path(__file__).with_name('asm_symbols.py')))['procedure_symbol']
IN_PLACE = ['TraceSpan', 'MarkPtr', 'MarkWord']
READERS = ['ScanRange', 'ScanTiled', 'ScanObj', 'ScanFrame']
REST = procedure_symbol('pasheap', 'MarkIn')
# a call or a jump to a routine, on amd64 and on arm64
BRANCH = re.compile(r'^\s*(?:call|jmp|bl|b)\s+(p_f\.[A-Za-z0-9_.]+)\s*$')


def routines(text):
    """the branches each routine of the unit makes to routines: {symbol: [targets]}"""
    found = {}
    current = None
    for line in text.splitlines():
        if line.startswith('p_f.') and line.endswith(':'):
            current = line[:-1]
            found[current] = []
        elif current is not None:
            m = BRANCH.match(line)
            if m:
                found[current].append(m[1])
    return found


def check(path):
    found = routines(Path(path).read_text())
    if procedure_symbol('pasheap', 'ScanRange') not in found:
        sys.exit(f'check_gc_mark_inplace: {path}: not the heap unit\'s assembly')
    for name in IN_PLACE:
        symbol = procedure_symbol('pasheap', name)
        callers = sorted(r for r, targets in found.items() if r != symbol and symbol in targets)
        if callers:
            sys.exit(f'check_gc_mark_inplace: {path}: {name} is called by {", ".join(callers)}; it should be in place')
    for name in READERS:
        symbol = procedure_symbol('pasheap', name)
        if symbol not in found:
            sys.exit(f'check_gc_mark_inplace: {path}: no routine {name}')
        if REST not in found[symbol]:
            sys.exit(f'check_gc_mark_inplace: {path}: {name} does not call MarkIn itself')
    return len(found)


if len(sys.argv) < 2:
    sys.exit(__doc__)
counts = [check(p) for p in sys.argv[1:]]
print('ok gc mark in place (%s)' % ', '.join(f'{p}: {n} routines' for p, n in zip(sys.argv[1:], counts)))
