#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A stack move asked for survives a stop asked for in between (P817).

The move's marker and the stop's share the guard word of a routine, and
sysmon, a stop of the world and rt_unlock's re-arm store the stop's
marker without reading the word. Until P817 a stop written between a
move request and the routine's next check lost the move: under
PASLANG_GCVERIFY a stack stayed where it was, and the forced relocation
checks of reductions, orderedsum and affinefill ended with their move
assertion once in some thousands of loaded runs. Byte G+189 now keeps
the request, and a stop that is served puts it back in the guard.

testdata/movestop asks for the move as the collector does.
scripts/inject_movestop.py, under gdb (QEMU's stub on arm64, as
scripts/check_nopre.py), writes the stop over it before the first check.
Three cases a build, with one P and no retry:

  durable  the routine stops first, then moves; its sum and data hold
  raw      the guard word alone, without the byte: the move is lost and
           the program ends with 6, which shows the injection bites
  stop     a stop alone is served and moves nothing

The program also runs each of its own two passing modes without gdb.

usage: check_movestop.py compiler build qemu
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
out_dir = build / "movestop-tests"
out_dir.mkdir(parents=True, exist_ok=True)
env = dict(os.environ, PASLANG_MAXPROCS="1", PASLANG_ASYNCPREEMPTOFF="1")
gdb = ["gdb", "-batch", "-nx", "-q", "-ex", "set debuginfod enabled off",
       "-ex", "set pagination off", "-ex", "set language c"]
LINE = re.compile(r"^movestop: injected (\d+), over (-?\d+), stops (\d+), moves (\d+), "
                  r"stop first (True|False), pending at stop (\w+), pending after move (\w+), "
                  r"exit (\w+)$", re.M)
# mode: (stops at least, moves, stop first, pending at stop, pending after move, exit, says ok)
WANT = {
    "durable": (1, 1, "True", "1", "0", "0", True),
    "raw": (1, 0, "True", "0", "None", "6", False),
    "stop": (1, 0, "True", "0", "None", "0", True),
}


def under_gdb(target, binary, mode):
    args = [] if mode == "durable" else [mode]
    if target == "amd64":
        r = subprocess.run([*gdb, "-ex", "source scripts/inject_movestop.py", "--args", str(binary), *args],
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
                    raise SystemExit("check_movestop: QEMU did not open its GDB socket")
                time.sleep(0.01)
            r = subprocess.run([*gdb, str(binary), "-ex", f"target remote {endpoint}",
                                "-ex", "source scripts/inject_movestop.py"],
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
        name = f"movestop-{target}" + "".join(flags).replace("-cpu", "-")
        binary = out_dir / name
        subprocess.run([compiler, "-target", target, "-Fu", str(units), *flags, "-o", str(binary),
                        "testdata/movestop.paslang"], check=True, timeout=300)
        for args in ([], ["stop"]):
            r = subprocess.run([*runner, str(binary), *args], env=env, capture_output=True, timeout=120)
            if r.returncode != 0 or r.stdout != b"ok\n":
                raise SystemExit(f"check_movestop {name} {args}: {r.returncode} {r.stdout!r} {r.stderr[-300:]!r}")
        for mode, (stops, moves, first, at_stop, after_move, status, ok) in WANT.items():
            text, guest = under_gdb(target, binary, mode)
            m = LINE.search(text)
            if m is None:
                raise SystemExit(f"check_movestop {name} {mode}: {text[-2000:]}")
            got = m.groups()
            if (got[0] != "1" or int(got[2]) < stops or int(got[3]) != moves or
                    got[4:] != (first, at_stop, after_move, status) or (b"ok\n" in guest) != ok):
                raise SystemExit(f"check_movestop {name} {mode}: {m.group(0)!r}, guest {guest[-200:]!r}")
        print(f"ok movestop {name} (a stop over a move request: stops, then moves; "
              f"the guard word alone loses the move; a stop alone moves nothing)", flush=True)
