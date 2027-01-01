#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A routine that calls nothing keeps its locals, parameters and Result
in registers, with no frame (P296). In the assembly paslangc wrote,
every routine whose name starts with flat has no frame (amd64 no
pushq %rbp and no word at %rbp; arm64 no stp x29, x30 and no x29) and no
stack check, Clamp3 at most --clamp=N instructions; Many, with more
variables than registers, keeps its frame. --arm reads arm64's.
With --tails=N the program is flattail: its routines named flat... end
in N jumps to other routines at least (P821).
"""

import re
import sys
from pathlib import Path
import runpy

_symbols = runpy.run_path(str(Path(__file__).with_name('asm_symbols.py')))
procedure_symbol = _symbols['procedure_symbol']



def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    arm = "--arm" in sys.argv[1:]
    clamp, tails = 99, 0
    for a in sys.argv[1:]:
        if a.startswith("--clamp="):
            clamp = int(a[8:])
        if a.startswith("--tails="):
            tails = int(a[8:])
    if len(args) != 1:
        raise SystemExit("usage: check_flatproc.py file.s [--arm] [--clamp=N]")
    lines = open(args[0]).read().splitlines()
    bodies, fn = {}, ""
    for l in lines:
        m = re.match(r"^(p_[A-Za-z0-9_.]+|rt_[A-Za-z0-9_]+|pas_main):$", l)
        if m:
            fn = m.group(1)
            bodies[fn] = []
            continue
        if fn:
            bodies[fn].append(l)
    frame = re.compile(r"stp x29, x30|\bx29\b|x28, #16" if arm else r"pushq %rbp|\(%rbp\)|cmpq 16\(%r14\)")
    flat = [f for f in bodies if (_symbols['program_name'](f).startswith('flat') or
             (f.startswith('p_m.') and _symbols['decode'](f)[1][1].startswith('flat') and
              _symbols['decode'](_symbols['decode'](f)[1][0]) == ('t_u', ('', 'tbox'), '')))]
    bad = []
    for f in flat:
        body = [l for l in bodies[f] if not l.startswith("  .") and not re.match(r"^\.L", l)]
        if any(frame.search(l) for l in body):
            bad.append(f"{f} has a frame or a stack check")
    if tails:
        jump = re.compile(r"  (b|jmp) p_f\.")
        n = [sum(bool(jump.match(l)) for l in bodies[f]) for f in flat]
        if sum(n) < tails or not all(n):
            bad.append(f"{sum(n)} jumps to other routines where {tails} are expected, one in each at least")
        if bad:
            raise SystemExit("check_flatproc: " + "; ".join(bad) + f" in {args[0]}")
        print(f"check_flatproc: {len(flat)} routines with no frame, {sum(n)} jumps to others in {args[0]}")
        return
    c = [l for l in bodies.get("p_f.0_10_flatclamp3", []) if l.startswith("  ") and not l.startswith("  .")]
    if len(c) > clamp:
        bad.append(f"flatclamp3 is {len(c)} instructions where {clamp} at most")
    if not any(frame.search(l) for l in bodies.get("p_f.0_4_many", [])):
        bad.append("many has no frame, though its variables outnumber the registers")
    if len(flat) < 8:
        bad.append(f"only {len(flat)} flat routines")
    if bad:
        raise SystemExit("check_flatproc: " + "; ".join(bad) + f" in {args[0]}")
    print(f"check_flatproc: {len(flat)} routines with no frame, Clamp3 {len(c)} instructions in {args[0]}")


if __name__ == "__main__":
    main()
