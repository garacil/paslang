#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A store into the routine's own frame calls no collector, and the same
statement keeps its call where the place may be in the heap (P698), read
in the assembly paslangc wrote for testdata/gcframestore.paslang with
-inline 0, amd64 or with --arm arm64.

Frame stores pointers, strings, slices and routine values into records
and arrays of its frame and copies whole records there; MakeCell fills
its own Result; FrameResult takes a function's result into a record of
its frame and clears it with Default: none of their instructions calls
a routine of pasheap that makes a store, nor the runtime's stub for a
pointer's. Each of the other routines makes the
same four stores into a place that is, or may be, in the heap: a var
parameter, a pointer's target, an object's field (in its method, from a
variable of the frame that holds the object, inside a with), a record
method's Self, a slice's element (the slice a parameter or a variable
of the frame), a global, a variable a closure took to its routine's box
(in the routine and in the closure) and an outer routine's variable.
Each must call the collector four times at least, with two single
pointer barriers for the node and the routine's environment (P748).

Three more make one store each that a mark beside the program must hear
of for the pointers it erases: a function's result assigned to a global
(the collector's copy, where the function's epilogue wrote the global
itself), and Default assigned to a global and to an element (the
collector's clear, where the emitter zeroed the place itself).
"""

import re
import sys

# any call of the collector's own routines: Frame makes none
COLLECTOR = re.compile(r"^  (?:call|bl) (?:p_f[.]7_pasheap\d+_(?:gcprobe|pasgc)\w+|rt_gcstore\w*)$")
# a call that makes a store the collector hears of: the runtime's stub for
# a pointer and pasheap's routines for a string or a slice
TRACKED = re.compile(r"^  (?:call|bl) (?:rt_gcstorep|p_f[.]7_pasheap\d+_gcprobe"
                     r"(?:assign|stringassign|stringmove|stringtake|sliceassign))$")

FRAME = ("p_f.0_5_frame", "p_f.0_8_makecell", "p_f.0_11_frameresult")
# one store each: the routine and the call of pasheap it must make
ONE = (
    ("p_f.0_12_globalresult", r"gcprobemove(value)?"),
    ("p_f.0_11_globalclear", r"gcprobeclear"),
    ("p_f.0_12_elementclear", r"gcprobeclear"),
)
HEAP = (
    "p_f.0_5_byref",
    "p_f.0_9_bypointer",
    "p_m.12_t_u.0_4_tbox3_put",
    "p_m.15_t_u.0_7_tkeeper3_put",
    "p_f.0_7_inslice",
    "p_f.0_8_inobject",
    "p_f.0_6_inwith",
    "p_f.0_10_inownslice",
    "p_f.0_8_inglobal",
    "p_f.0_5_taken",
    "p_a.13_p_f.0_5_taken1_2",
    "p_n.13_p_f.0_5_outer5_inner",
)


def body(lines, name):
    out, on = [], False
    for l in lines:
        if l == name + ":":
            on = True
            continue
        # the routine ends at its frame's size (amd64) or at the next routine
        if on and (re.match(r"^\.set \.Lfr", l) or re.match(r"^[A-Za-z_][\w.]*:$", l)):
            break
        if on:
            out.append(l)
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1:
        raise SystemExit("usage: check_framestore.py file.s [--arm]")
    lines = open(args[0]).read().splitlines()
    bad = []
    for name in FRAME:
        b = body(lines, name)
        if not b:
            bad.append(f"{name}: not in {args[0]}")
        calls = [l.strip() for l in b if COLLECTOR.match(l)]
        if calls:
            bad.append(f"{name}: {len(calls)} stores into its frame call the collector: {calls[0]}")
    for name, routine in ONE:
        b = body(lines, name)
        if not b:
            bad.append(f"{name}: not in {args[0]}")
        elif not any(re.match(r"^  (?:call|bl) p_f[.]7_pasheap\d+_" + routine + "$", l) for l in b):
            bad.append(f"{name}: no call of the collector's {routine.split('(')[0]}")
    total = 0
    for name in HEAP:
        b = body(lines, name)
        if not b:
            bad.append(f"{name}: not in {args[0]}")
            continue
        n = sum(1 for l in b if TRACKED.match(l))
        total += n
        if sum(l.endswith(" rt_gcstorep") for l in b) < 2 or any("gcprobemove" in l for l in b):
            bad.append(f"{name}: expected pointer barriers for Node and Fn, no block copy")
        if n < 4:
            bad.append(f"{name}: {n} stores call the collector, 4 at least")
    if bad:
        print("\n".join(bad[:12]))
        raise SystemExit(f"check_framestore: {len(bad)} routines wrong in {args[0]}")
    print(f"check_framestore: no call for the frame's stores, {total} for the heap's in {args[0]}")


if __name__ == "__main__":
    main()
