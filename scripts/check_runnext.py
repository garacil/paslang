#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""A routine made while the other threads go to sleep is run by one of them (P727).

A routine made or readied goes to its maker's processor as the next one
to run, and wakes a thread only when none is looking for work and one
is idle. A thread with nothing to run passes two moments that fell
between those tests. After the last of its looks it was still counted
among the threads that look, so the maker woke nobody, and the looks it
took once it had given up that place did not see a processor's next
routine. And between giving up that place and counting itself idle it
was neither, so with every thread started the maker woke nobody again.
The routine then waited for its own processor: a time slice, or, when
its maker's thread went on into a collection, the whole cycle, with
every other thread asleep.

testdata/runnext makes a routine and waits for it in a loop that calls
nothing, so its thread never comes to schedule, as one that collects
does not, and the program ends only if another thread runs the
routine. Alone it does. Under gdb (QEMU's stub on arm64, as
scripts/check_nopre.py does) scripts/inject_runnext.py holds the only
other thread in each of the two moments while the routine is made: the
program must end the same.

usage: check_runnext.py compiler build qemu
"""

import os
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
expected = b"the routine ran\n"
env = dict(os.environ)
for name in ("PASLANG_GC", "PASLANG_GCSTRESS", "PASLANG_GCPOISON", "PASLANG_GCAUDIT", "PASLANG_GCVERIFY",
             "PASLANG_GCWORKERS", "PASLANG_ASYNCPREEMPTOFF"):
    env.pop(name, None)
# One other thread, and no signal that asks the program's own to yield
# while it waits for the debugger: QEMU's stub reports each signal of
# the program as a stop of its own.
held = dict(env, PASLANG_MAXPROCS="2", PASLANG_ASYNCPREEMPTOFF="1")
gdb = ["gdb", "-batch", "-nx", "-q", "-ex", "set debuginfod enabled off",
       "-ex", "set pagination off", "-ex", "set language c"]
PLACES = (("0", "after its last look"), ("1", "before it counted itself idle"))


def native(binary, place):
    process = subprocess.Popen([*gdb, "-ex", f"set $runnext_place = {place}", "-ex", "source scripts/inject_runnext.py",
                                "--args", str(binary), "held"],
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=held, start_new_session=True)
    try:
        out, _ = process.communicate(timeout=120)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        out, _ = process.communicate()
        return out, out, "timeout"
    return out, out, None


def guest(binary, place):
    with tempfile.TemporaryDirectory(prefix="pl-gdb-") as socket_dir:
        endpoint = Path(socket_dir) / "gdb.sock"
        process = subprocess.Popen([*qemu, "-g", str(endpoint), str(binary), "held"], env=held,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
        out = b""
        try:
            deadline = time.monotonic() + 10
            while not endpoint.exists():
                if process.poll() is not None or time.monotonic() >= deadline:
                    raise SystemExit("check_runnext: QEMU did not open its GDB socket")
                time.sleep(0.01)
            r = subprocess.run([*gdb, str(binary), "-ex", f"target remote {endpoint}",
                                "-ex", f"set $runnext_place = {place}", "-ex", "source scripts/inject_runnext.py"],
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=held, timeout=120)
            out = r.stdout
            said, _ = process.communicate(timeout=120)
            return out, said, process.returncode
        except subprocess.TimeoutExpired as e:
            return out or (e.stdout or b""), b"", "timeout"
        finally:
            if process.poll() is None:
                os.killpg(process.pid, signal.SIGKILL)
                process.communicate()


for target in ("amd64", "arm64"):
    binary = build / f"runnext-gdb-{target}"
    subprocess.run([compiler, "-target", target, "-Fu", str(build if target == "amd64" else build / "a64"),
                    "-o", str(binary), "testdata/runnext.paslang"], check=True, timeout=300)
    runner = [] if target == "amd64" else qemu
    for procs in ("2", "4"):
        r = subprocess.run([*runner, str(binary)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           env=dict(env, PASLANG_MAXPROCS=procs), timeout=120)
        if r.returncode != 0 or r.stdout != expected:
            raise SystemExit(f"check_runnext {target}: alone on {procs} processors the program ended "
                             f"{r.returncode} and said {r.stdout[-400:]!r}")
    for place, moment in PLACES:
        out, said, status = (native if target == "amd64" else guest)(binary, place)
        if b"runnext: released" not in out:
            raise SystemExit(f"check_runnext {target}: the thread was not held {moment} and let go: "
                             f"{out.decode(errors='replace')[-2000:]}")
        if status == "timeout":
            raise SystemExit(f"check_runnext {target}: a routine made beside a thread held {moment} never ran")
        if expected not in said or status not in (None, 0) or b"exited with code" in said:
            raise SystemExit(f"check_runnext {target}: with the other thread held {moment} the program "
                             f"said {said[-400:]!r}")
    print(f"ok runnext {target} (alone on 2 and 4 processors, and with the other thread held after its "
          f"last look and before it counted itself idle)", flush=True)
