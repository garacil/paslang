#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A stop request withdrawn before rt_morestack reads it grows nothing (P723).

A stack check that finds a stop's marker in the guard word sends the
routine to rt_morestack, which reads the word again. Until P723 a word
that asked for nothing by then meant a growth: the stack doubled though
the routine had room. No path of the runtime withdraws a request in
between (only the routine restores its own guard, and the pasasync table
keeps a signal from stopping it there, scripts/check_pasasync.py), so
the fault needed a debugger to show. rt_morestack now compares what the
check compared with the guard it reads, and goes back to the check when
the room is enough.

scripts/inject_nogrow.py, under gdb (QEMU's stub on arm64), writes the
marker at the check and takes it back at the call. Five cases a build,
with one P:

  prologue, loop     withdrawn: no stop, no growth, the stack keeps its size
  prologue, loop     kept: the stop is served and nothing grows, which
                     shows the marker reached rt_morestack
  short              no injection: a recursion that needs room still grows

usage: check_nogrow.py compiler build qemu
"""

import os
import re
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

compiler, build = sys.argv[1], Path(sys.argv[2])
qemu = sys.argv[3:]
if not qemu:
    raise SystemExit(__doc__)
out_dir = build / "nogrow-tests"
out_dir.mkdir(parents=True, exist_ok=True)
base = dict(os.environ, PASLANG_MAXPROCS="1", PASLANG_ASYNCPREEMPTOFF="1")
gdb = ["gdb", "-batch", "-nx", "-q", "-ex", "set debuginfod enabled off",
       "-ex", "set pagination off", "-ex", "set language c"]
LINE = re.compile(r"^nogrow: injected (\d+), withdrawn (\d+), stops (\d+), grows (\d+), "
                  r"before (\d+), after (\d+), exit (\w+)$", re.M)
# (site, withdrawn): what the run must show
CASES = (("prologue", 1), ("loop", 1), ("prologue", 0), ("loop", 0), ("none", 0))


def under_gdb(target, binary, site, withdraw):
    env = dict(base, NOGROW_SITE=site, NOGROW_WITHDRAW=str(withdraw))
    args = ["short"] if site == "none" else []
    if target == "amd64":
        r = subprocess.run([*gdb, "-ex", "source scripts/inject_nogrow.py", "--args", str(binary), *args],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, timeout=600)
        return r.stdout.decode(errors="replace"), r.stdout
    with tempfile.TemporaryDirectory(prefix="pl-gdb-") as socket_dir:
        endpoint = Path(socket_dir) / "gdb.sock"
        process = subprocess.Popen([*qemu, "-g", str(endpoint), str(binary), *args], env=env,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                   start_new_session=True)
        try:
            deadline = time.monotonic() + 10
            while not endpoint.exists():
                if process.poll() is not None or time.monotonic() >= deadline:
                    raise SystemExit("check_nogrow: QEMU did not open its GDB socket")
                time.sleep(0.01)
            r = subprocess.run([*gdb, str(binary), "-ex", f"target remote {endpoint}",
                                "-ex", "source scripts/inject_nogrow.py"],
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, timeout=600)
            guest, _ = process.communicate(timeout=60)
        finally:
            if process.poll() is None:
                os.killpg(process.pid, signal.SIGKILL)
                process.communicate()
    return r.stdout.decode(errors="replace"), guest


for target in ("amd64", "arm64"):
    units = build if target == "amd64" else build / "a64"
    runner = [] if target == "amd64" else list(qemu)
    for flags in ([], ["-debug"], ["-checkptr"], ["-cpu", "base"]):
        name = f"nogrow-{target}" + "".join(flags).replace("-cpu", "-")
        binary = out_dir / name
        subprocess.run([compiler, "-target", target, "-Fu", str(units), *flags, "-o", str(binary),
                        "testdata/nogrow.paslang"], check=True, timeout=300)
        for args in ([], ["short"]):
            r = subprocess.run([*runner, str(binary), *args], env=base, capture_output=True, timeout=120)
            if r.returncode != 0 or r.stdout != b"ok\n":
                raise SystemExit(f"check_nogrow {name} {args}: {r.returncode} {r.stdout!r} {r.stderr[-300:]!r}")
        for site, withdraw in CASES:
            text, guest = under_gdb(target, binary, site, withdraw)
            m = LINE.search(text)
            if m is None:
                raise SystemExit(f"check_nogrow {name} {site} {withdraw}: {text[-2000:]}")
            injected, withdrawn, stops, grows, before, after = map(int, m.groups()[:6])
            if site == "none":
                good = injected == 0 and grows >= 1 and after > before
            elif withdraw:
                good = (injected, withdrawn, stops, grows) == (1, 1, 0, 0) and after == before
            else:
                good = (injected, withdrawn, grows) == (1, 0, 0) and stops >= 1 and after == before
            if not good or m.group(7) != "0" or b"ok\n" not in guest:
                raise SystemExit(f"check_nogrow {name} {site} {withdraw}: {m.group(0)!r}, guest {guest[-200:]!r}")
        print(f"ok nogrow {name} (a request withdrawn at a prologue's or a loop's check grows nothing; "
              f"one kept is served; a short stack still grows)", flush=True)
