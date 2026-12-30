#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""The box of a routine takes its link and its parameters through the
collector (P746), read in the assembly paslangc wrote for
testdata/gcboxparam.paslang, amd64 or with --arm arm64.

A routine whose closures use its variables makes a block for them
before its body, and copies into it its parent's link and each
parameter the closures use. The block may be made while a collection
marks, which never reads it, so each copy of what may be a pointer is a
store the collector hears of: the runtime's stub for a word (a pointer,
Self, the link), pasheap's assignment of a string and its move of a
record, with the marks of a record's strings afterwards. Only a
parameter with no pointer is moved by the machine.

Between the call that makes the block and the first line of the body,
each routine of the test makes the calls listed here, in this order,
and no more machine stores into the block than its parameters without
pointers. None copies words in a loop. Publish (P748) also transfers a
closure, method and interface into a new heap record during the mark.
It must report exactly three pointers in field order.
"""

import re
import sys

# the routine, the collector's routines its box calls in order, and how
# many of its parameters hold no pointer
BOXES = (
    ("p_f.0_8_keepcell", ("rt_gcstorep",), 1),
    ("p_m.15_t_u.0_7_tholder6_keeper", ("rt_gcstorep",), 1),
    ("p_f.0_8_keepname", ("gcprobestringassign",), 1),
    ("p_f.0_8_keeppair", ("gcprobemove",), 1),
    ("p_f.0_9_keepnamed", ("gcprobemovevalue", "rt_strshare"), 1),
    ("p_f.0_5_outer", ("rt_gcstorep",), 1),
    # a routine made inside another: the link first, then its parameter
    ("p_a.13_p_f.0_5_outer1_6", ("rt_gcstorep", "rt_gcstorep"), 0),
)

CALL = re.compile(r"^  (?:call|bl) (?:p_f[.]7_pasheap\d+_)?(\w+)$")
MADE = re.compile(r"^  (?:call|bl) rt_alloc$")
LINE = re.compile(r"^[.]LL\d+:$")
# a machine store through the register that holds the block
STORE = (re.compile(r"^  mov\w* %\w+, -?\d*[(]%rax[)]$"),
         re.compile(r"^  st[rp]\w* .*\[x0\b[^]]*\]!?$"))
# a copy of several words: the string move, or a branch back
LOOP = (re.compile(r"^  rep\b|^  movs[bwlq]?$"),
        re.compile(r"^  (?:b[.]\w+|cbn?z|tbn?z|subs)\b"))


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
    arm = 1 if "--arm" in sys.argv[1:] else 0
    if len(args) != 1:
        raise SystemExit("usage: check_boxparam.py file.s [--arm]")
    lines = open(args[0]).read().splitlines()
    bad = []
    tracked = plain = 0
    for name, wanted, numbers in BOXES:
        b = body(lines, name)
        made = next((i for i, l in enumerate(b) if MADE.match(l)), None)
        first = next((i for i, l in enumerate(b) if LINE.match(l)), None)
        if made is None or first is None or first < made:
            bad.append(f"{name}: no block made before its body in {args[0]}")
            continue
        box = b[made + 1:first]
        calls = tuple(m.group(1) for m in map(CALL.match, box) if m)
        stores = [l.strip() for l in box if STORE[arm].match(l)]
        loops = [l.strip() for l in box if LOOP[arm].search(l)]
        if calls != wanted:
            bad.append(f"{name}: its box calls {' '.join(calls) or 'nothing'}, not {' '.join(wanted)}")
        if len(stores) > numbers:
            bad.append(f"{name}: {len(stores)} machine stores into its box, {numbers} of its parameters hold no pointer: {stores[-1]}")
        if loops:
            bad.append(f"{name}: its box copies words in a loop: {loops[0]}")
        tracked += len(calls)
        plain += len(stores)
    publish = body(lines, "p_f.0_7_publish")
    tracked_pairs = [m.group(1) for m in map(CALL.match, publish)
                     if m and m.group(1) not in ("rt_morestack", "rt_morestackpoll")]
    if tracked_pairs != ["rt_gcstorep"] * 3:
        bad.append(f"Publish: expected one pointer store per pair, got {tracked_pairs}")
    if bad:
        print("\n".join(bad[:12]))
        raise SystemExit(f"check_boxparam: {len(bad)} boxes wrong in {args[0]}")
    print(f"check_boxparam: {tracked} calls of the collector and {plain} machine stores of numbers in {len(BOXES)} boxes of {args[0]}")


if __name__ == "__main__":
    main()
