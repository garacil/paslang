#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""The count of the collector's list of routines changes only atomically (P747).

The scheduler notes a routine in pasheap's GcRootLog by taking a place
with an atomic add of GcRootN (rt_gcrootnote). Threads no collection
stops do so while the collector works: the one that polls while it is
idle, one on its last look before it sleeps, the monitor. So pasheap
itself may change the count only as they do, with an atomic add for an
entry of its own or a compare-and-swap back to zero, and reads it with
an atomic load. Before 1.3.124 it wrote its entries at a count it had
read and added one with a plain instruction: a note between the two
took the same place, or left the next one for ever empty, and the mark
of the stacks that sleep died on it.

In the assembly of the unit (file.s, --arm for arm64) every use of
v_pasheap.gcrootn takes its address, and what follows is one of three:
a load through it (ldar on arm64), a call of rt_xadd, a call of rt_cas.
A store through it, an add to it or a read by name is refused. The
dynamic half, a place that is taken and not yet written, is
scripts/check_rootnote.py.

usage: check_rootlog.py pasheap.s [--arm]
"""

import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
arm = "--arm" in sys.argv[2:]
NAME = "v_pasheap.gcrootn"
lines = path.read_text().splitlines()
uses = {"load": 0, "rt_xadd": 0, "rt_cas": 0}
routine = "?"


def fail(at, why):
    raise SystemExit(f"check_rootlog: {path}:{at + 1}: in {routine} {why}: {lines[at].strip()}")


def code(start):
    """The instructions after a line, up to the next label or branch."""
    for at in range(start + 1, min(start + 12, len(lines))):
        text = lines[at].strip()
        if not text or text.startswith(".loc") or text.startswith(".cfi"):
            continue
        if text.endswith(":"):
            if text.startswith(".Lgm") or text.startswith(".LL"):
                continue
            return
        yield at, text


at = 0
while at < len(lines):
    text = lines[at].strip()
    if re.fullmatch(r"p_[a-z]\.[^ ]*:", text):
        routine = text[:-1]
    if not re.search(re.escape(NAME) + r"(?![a-z0-9_])", text) or text.startswith(".") or text == NAME + ":":
        at += 1
        continue
    if arm:
        if text == f"adrp x0, {NAME}":
            at += 1
            continue
        if text != f"add x0, x0, :lo12:{NAME}":
            fail(at, "the count is used in a form that is not its address in x0")
        register, load = "x0", r"ldar x\d+, \[x0\]"
        call = r"bl (rt_\w+|p_\S+)"
    else:
        m = re.fullmatch(r"leaq " + re.escape(NAME) + r"\(%rip\), (%r\w+)", text)
        if not m:
            fail(at, "the count is read or written by name, not through an atomic load, add or compare-and-swap")
        register, load = m.group(1), r"movq \(" + re.escape(m.group(1)) + r"\), %r\w+"
        call = r"call (rt_\w+|p_\S+)"
    found = None
    for there, after in code(at):
        if re.fullmatch(load, after):
            found = "load"
            break
        m = re.fullmatch(call, after)
        if m:
            if m.group(1) not in ("rt_xadd", "rt_cas") or register not in ("x0", "%rdi"):
                fail(there, "the address of the count goes to something that is not an atomic add or a "
                            "compare-and-swap")
            found = m.group(1)
            break
        # the other arguments of the call may be set meanwhile, never the register that holds the address
        if re.search(r"(?<![\w%])" + re.escape(register) + r"(?!\w)", after):
            fail(there, "the address of the count is used by an instruction that is neither an atomic load "
                        "nor the call of an atomic add or a compare-and-swap")
    if found is None:
        fail(at, "the address of the count is taken and no atomic load, add or compare-and-swap follows")
    uses[found] += 1
    at += 1
missing = [name for name, n in uses.items() if n == 0]
if missing:
    raise SystemExit(f"check_rootlog: {path}: the count is never used by {', '.join(missing)}: "
                     f"the unit no longer keeps the list this check reads")
print(f"ok rootlog {'arm64' if arm else 'amd64'} (the count of the list of routines: {uses['load']} atomic loads, "
      f"{uses['rt_xadd']} atomic adds, {uses['rt_cas']} compare-and-swap, nothing else)")
