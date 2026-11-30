#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""The quick path of a tracked store has no place to stop (P698).

pasheap's RangeIsQuiet answers whether the collector must hear of a
store, and its caller stores at once when it need not. That is sound
only while nothing between the test and the store can stop the routine
for a cycle: a routine stops at the stack check of a Pascal routine's
prologue, so the path may call none. In the assembly of the unit
(file.s, --arm for arm64):

  rangeisquiet calls nothing but the stack check of its own prologue
  (rt_morestack) and the runtime's fatal stops (rt_boundsfail and its
  kin, which do not return);

  each routine that stores on its answer (gcprobestore, gcprobeassign,
  gcprobestringassign, gcprobestringmove, gcprobestringtake,
  gcprobesliceassign, probemove, pasgcfill, gcprobeclear) calls
  two Pascal routines and no more, rangeisquiet and then the locked
  routine it falls back to; its other calls are the runtime's assembly
  stubs (rt_...), which have no prologue. A third Pascal call would be a
  place to stop between the test and the store.

With --runtime the file is a program's assembly, which carries the
runtime: its stub rt_gcstorep, the same test in assembly for the store
of a pointer, calls nothing at all, stores once, and leaves by its
return or by one jump to pasheap's GcProbeAssign; and no code of the
program calls GcProbeAssign past the stub.
"""

import re
import sys

FALLBACK = {
    "gcprobestore": "gcprobestorelocked",
    "gcprobeassign": "gcprobestorelocked",
    "gcprobestringassign": "probestringassign",
    "gcprobestringmove": "probestringassign",
    "gcprobestringtake": "probestringassign",
    "gcprobesliceassign": "probesliceassign",
    "probemove": "probemovelocked",
    "pasgcfill": "pasgcfilllocked",
    "gcprobeclear": "pasgcfilllocked",
}


def routines(lines):
    found, name = {}, ""
    for line in lines:
        m = re.match(r"^(p_[A-Za-z0-9_.]+|rt_[A-Za-z0-9_]+):$", line)
        if m:
            name = m.group(1)
            found[name] = []
            continue
        if name:
            found[name].append(line.strip())
    return found


def one(found, suffix, path):
    names = [n for n in found if re.match(r"^p_f[.]7_pasheap[0-9]+_" + suffix + "$", n)]
    if len(names) != 1:
        raise SystemExit(f"check_quietstore: {len(names)} routines named {suffix} in {path}")
    return found[names[0]]


def calls(body, arm, name):
    pattern = r"^bl\s+(\S+)$" if arm else r"^call\s+(\S+)$"
    targets = []
    for line in body:
        m = re.match(pattern, line)
        if m:
            targets.append(m.group(1))
        elif re.match(r"^(blr\s|call\s+\*|br\s|jmp\s+\*)", line):
            raise SystemExit(f"check_quietstore: {name} has an indirect transfer: {line}")
    return targets


def runtime(path, arm):
    lines = open(path).read().splitlines()
    found = routines(lines)
    if "rt_gcstorep" not in found:
        raise SystemExit(f"check_quietstore: no rt_gcstorep in {path}")
    body = found["rt_gcstorep"]
    if calls(body, arm, "rt_gcstorep"):
        raise SystemExit(f"check_quietstore: rt_gcstorep calls {', '.join(calls(body, arm, 'rt_gcstorep'))} in {path}")
    store = "str x0, [x1]" if arm else "movq %rdi, (%rsi)"
    leave = r"^b\s+p_f[.]7_pasheap13_gcprobeassign$" if arm else r"^jmp\s+p_f[.]7_pasheap13_gcprobeassign$"
    if body.count(store) != 1 or sum(bool(re.match(leave, line)) for line in body) != 1 or "ret" not in body:
        raise SystemExit(f"check_quietstore: rt_gcstorep is not one store, one return and one jump on in {path}")
    direct = r"^bl\s+p_f[.]7_pasheap13_gcprobeassign$" if arm else r"^call\s+p_f[.]7_pasheap13_gcprobeassign$"
    past = [line for line in lines if re.match(direct, line.strip())]
    if past:
        raise SystemExit(f"check_quietstore: {len(past)} calls of GcProbeAssign past the stub in {path}")
    stub = "bl rt_gcstorep" if arm else "call rt_gcstorep"
    used = sum(line.strip() == stub for line in lines)
    if used == 0:
        raise SystemExit(f"check_quietstore: no store of a pointer goes through rt_gcstorep in {path}")
    print(f"check_quietstore: rt_gcstorep calls nothing and takes {used} stores of a pointer in {path}")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    arm = "--arm" in sys.argv[1:]
    if len(args) != 1:
        raise SystemExit("usage: check_quietstore.py pasheap.s [--arm] | program.s --runtime [--arm]")
    path = args[0]
    if "--runtime" in sys.argv[1:]:
        runtime(path, arm)
        return
    found = routines(open(path).read().splitlines())
    quiet = calls(one(found, "rangeisquiet", path), arm, "rangeisquiet")
    stray = [t for t in quiet if not t.startswith("rt_")]
    if stray:
        raise SystemExit(f"check_quietstore: rangeisquiet calls {', '.join(stray)} in {path}")
    if "rt_morestack" not in quiet:
        raise SystemExit(f"check_quietstore: rangeisquiet has no stack check to recognise in {path}")
    for name, fallback in FALLBACK.items():
        targets = calls(one(found, name, path), arm, name)
        pascal = [t for t in targets if not t.startswith("rt_")]
        want = [r"^p_f[.]7_pasheap[0-9]+_rangeisquiet$", r"^p_f[.]7_pasheap[0-9]+_" + fallback + "$"]
        if len(pascal) != 2 or not all(re.match(w, t) for w, t in zip(want, pascal)):
            raise SystemExit(f"check_quietstore: {name} calls {', '.join(pascal) or 'nothing'}; "
                             f"rangeisquiet then {fallback} alone are allowed, in {path}")
    print(f"check_quietstore: rangeisquiet and the {len(FALLBACK)} routines that store on its answer "
          f"call no other Pascal routine in {path}")


if __name__ == "__main__":
    main()
