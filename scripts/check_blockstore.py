#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A record goes to a place of the heap through the collector whatever
gives it (P698), read in the assembly paslangc wrote for
testdata/gcblockstore.paslang with -inline 0, amd64 or with --arm arm64.

Each routine stores into an element of a slice a record that comes from
an interface's method, a property, a routine value, a method value, a
receive or a map, and two of them a record of two words that comes back
in registers. Each must call pasheap's block copy (GcProbeMove, or
GcProbeMoveValue for a record with a string) and must not call
rt_memcpy, the emitter's own copy, which told the collector nothing.
"""

import re
import sys

ROUTINES = (
    "p_f.0_11_byinterface",
    "p_f.0_10_byproperty",
    "p_f.0_9_byroutine",
    "p_f.0_8_bymethod",
    "p_f.0_9_byreceive",
    "p_f.0_5_bymap",
    "p_f.0_15_linkbyinterface",
    "p_f.0_13_linkbyroutine",
)
COPY = re.compile(r"^  (?:call|bl) p_f[.]7_pasheap\d+_gcprobemove(?:value)?$")
PLAIN = re.compile(r"^  (?:call|bl) rt_memcpy$")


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
        raise SystemExit("usage: check_blockstore.py file.s [--arm]")
    lines = open(args[0]).read().splitlines()
    bad = []
    for name in ROUTINES:
        b = body(lines, name)
        if not b:
            bad.append(f"{name}: not in {args[0]}")
            continue
        if not any(COPY.match(l) for l in b):
            bad.append(f"{name}: no call of the collector's copy")
        if any(PLAIN.match(l) for l in b):
            bad.append(f"{name}: rt_memcpy copies its record")
    if bad:
        print("\n".join(bad))
        raise SystemExit(f"check_blockstore: {len(bad)} routines wrong in {args[0]}")
    print(f"check_blockstore: {len(ROUTINES)} records go to their elements through the collector in {args[0]}")


if __name__ == "__main__":
    main()
