#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""A read of the runtime keeps its buffer in a stack that moves (P718).

The routine that runs the background collections reads its eventfd into
a local. The address went down to the system call as a number, which a
stack's map does not move: after a move at the check of the read's loop
the kernel wrote the count into the stack the routine had left, and a
routine that had taken that stack found 1 where it kept a slice's
length. testdata/gcstackread adds up such slices; its slow mode keeps
the reader reading while one routine allocates a millisecond at a time.
Under gdb (QEMU's stub on arm64, as scripts/check_nopre.py does),
scripts/inject_stackread.py moves the reader's stack at the checks of
that path, the reads taking turns, and looks at the buffer of each
read: all of them must lie in the stack the routine has then, the stack
must have moved at each check that was asked, and the program must end
as it does alone.

The moves are the debugger's, so the collector's own are left off, and
no signal asks the reader to yield while gdb holds it: QEMU's stub
reports each signal of the program as a stop of its own.

usage: check_stackread.py compiler build qemu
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
expected = b"ok 8 full collections\n"
env = dict(os.environ, PASLANG_MAXPROCS="4", PASLANG_ASYNCPREEMPTOFF="1")
for name in ("PASLANG_GC", "PASLANG_GCSTRESS", "PASLANG_GCPOISON", "PASLANG_GCAUDIT",
             "PASLANG_GCVERIFY", "PASLANG_GCWORKERS"):
    env.pop(name, None)
gdb = ["gdb", "-batch", "-nx", "-q", "-ex", "set debuginfod enabled off",
       "-ex", "set pagination off", "-ex", "set language c"]
for target in ("amd64", "arm64"):
    binary = build / f"gcstackread-gdb-{target}"
    subprocess.run([compiler, "-target", target, "-Fu", str(build if target == "amd64" else build / "a64"),
                    "-o", str(binary), "testdata/gcstackread.paslang"], check=True, timeout=300)
    if target == "amd64":
        r = subprocess.run([*gdb, "-ex", "source scripts/inject_stackread.py", "--args", str(binary), "slow"],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, timeout=600)
        out, guest = r.stdout, r.stdout
    else:
        with tempfile.TemporaryDirectory(prefix="pl-gdb-") as socket_dir:
            endpoint = Path(socket_dir) / "gdb.sock"
            process = subprocess.Popen([*qemu, "-g", str(endpoint), str(binary), "slow"], env=env,
                                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                       start_new_session=True)
            try:
                deadline = time.monotonic() + 10
                while not endpoint.exists():
                    if process.poll() is not None or time.monotonic() >= deadline:
                        raise SystemExit("check_stackread: QEMU did not open its GDB socket")
                    time.sleep(0.01)
                r = subprocess.run([*gdb, str(binary), "-ex", f"target remote {endpoint}",
                                    "-ex", "source scripts/inject_stackread.py"],
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, timeout=600)
                out = r.stdout
                guest, _ = process.communicate(timeout=120)
            finally:
                if process.poll() is None:
                    os.killpg(process.pid, signal.SIGKILL)
                    process.communicate()
    text = out.decode(errors="replace")
    m = re.search(r"^stackread: (\d+) reads, (\d+) moves, unmoved: (\[.*\]), outside: (\[.*\])$", text, re.M)
    if m is None:
        raise SystemExit(f"check_stackread {target}: {text[-2000:]}")
    reads, moves = int(m.group(1)), int(m.group(2))
    if m.group(4) != "[]":
        raise SystemExit(f"check_stackread {target}: a read outside the routine's stack: {m.group(0)}")
    # One check at least before each read, two before every third.
    if reads < 6 or moves < reads + reads // 3 or m.group(3) != "[]":
        raise SystemExit(f"check_stackread {target}: the stack did not move at each check: {m.group(0)}")
    if expected not in guest:
        raise SystemExit(f"check_stackread {target}: the program said {guest[-400:]!r}")
    print(f"ok stackread {target} ({reads} reads, {moves} moves, every buffer in the moved stack)", flush=True)
