#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A routine that takes a thread owes no stop (P817, P913).

A stop's marker written in the guard word of a routine that then yields
by itself is stale when the routine comes back. Until P817 the routine
stopped again at its first check, behind everything on the global
queue. rt_execute restores the word; since P913 it reads the sign of
the word first and writes only when the word holds a request.

testdata/resumestop writes the marker and yields in one assembly block,
past every check, and reads the guard when it has the thread again.
Two cases a build, with one P:

  stale  the guard is the real one again; a marker written while the
         routine runs is still served
  move   with a stack move pending (G+189) the stale stop goes and the
         move's request comes back: the next check moves the stack

On amd64 scripts/inject_resumestop.py, under gdb, reads what rt_lock
and rt_unlock record of the global lock, in line since P913. Every
build keeps the holder: the caller of rt_globput in rt_glocksite while
it holds the lock, 0 with the lock free. Since P914 only a -debug
build writes the diagnostic ring, a lock and its unlock with the lock
free; the other builds leave the ring and its sequence untouched.

usage: check_resumestop.py compiler build qemu
"""

import os
import re
import subprocess
import sys
from pathlib import Path

compiler, build = sys.argv[1], Path(sys.argv[2])
qemu = sys.argv[3:]
if not qemu:
    raise SystemExit(__doc__)
out_dir = build / "resumestop-tests"
out_dir.mkdir(parents=True, exist_ok=True)
env = dict(os.environ, PASLANG_MAXPROCS="1", PASLANG_ASYNCPREEMPTOFF="1")
gdb = ["gdb", "-batch", "-nx", "-q", "-ex", "set debuginfod enabled off",
       "-ex", "set pagination off", "-ex", "set language c"]
LINE = re.compile(r"^resumestop: ring (.+), exit (\w+)$", re.M)

for target in ("amd64", "arm64"):
    units = build if target == "amd64" else build / "a64"
    runner = [] if target == "amd64" else list(qemu)
    for flags in ([], ["-debug"], ["-checkptr"], ["-cpu", "base"]):
        name = f"resumestop-{target}" + "".join(flags).replace("-cpu", "-")
        binary = out_dir / name
        subprocess.run([compiler, "-target", target, "-Fu", str(units), *flags, "-o", str(binary),
                        "testdata/resumestop.paslang"], check=True, timeout=300)
        for args in ([], ["move"]):
            r = subprocess.run([*runner, str(binary), *args], env=env, capture_output=True, timeout=120)
            if r.returncode != 0 or r.stdout != b"ok\n":
                raise SystemExit(f"check_resumestop {name} {args}: {r.returncode} {r.stdout!r} {r.stderr[-300:]!r}")
        ring = ""
        if target == "amd64":
            debug = flags == ["-debug"]
            r = subprocess.run([*gdb, "-ex", "source scripts/inject_resumestop.py", "--args", str(binary)],
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                               env=dict(env, RESUMESTOP_RING="1" if debug else "0"), timeout=600)
            text = r.stdout.decode(errors="replace")
            m = LINE.search(text)
            if m is None or m.groups() != ("ok", "0") or text.count("ok\n") != 1:
                raise SystemExit(f"check_resumestop {name} ring: {text[-2000:]}")
            ring = "; rt_glocksite names the holder of the global lock and "
            ring += "the lock ring holds each lock and unlock" if debug else "the lock ring is not written"
        print(f"ok resumestop {name} (a stop left in the guard of a routine that yields is gone when "
              f"it comes back; a pending move comes back in its place{ring})", flush=True)
