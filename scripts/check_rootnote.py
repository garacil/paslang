#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""The collector waits for a place of its list of routines that was taken and is not yet written (P747).

Whoever makes a routine, readies one or gives one a thread notes it in
the list of the routines the collector reads again (rt_gcrootnote): a
place is taken with one atomic add and the routine is written in it
afterwards. A thread that runs routines is never stopped between the
two. The thread that polls while it is idle and the monitor are not
stopped at all, and both ready the routines the descriptors wake, so a
collection that reads the list with the world stopped can find a place
taken and empty. It read it as it was: a place never used held nothing,
and the mark of the stacks that sleep died of it (a nil pointer
dereference in pasheap, about once in ninety runs of the proxy's
self-test); a place used before held the routine of an earlier cycle,
and the collection ended without the one being noted.

testdata/gcrootnote holds a young mark open and makes a descriptor
readable beside it, with two processors, both busy, so that the monitor
readies the routine that waits on it. Under gdb (QEMU's stub on arm64,
as scripts/check_nopre.py does) scripts/inject_rootnote.py holds the
monitor between its add and its write and lets it go only when the
collector waits for that place: the program must end as it does alone,
with a place never used ("fresh"), which is set aside in the last stop
of the mark and read after it, and with one an earlier collection left
a routine in ("used"), read in that stop. With "cut" the descriptor is
readable before the collection begins and the thread that polls while
it is idle is the one held, or the monitor if it looked first: the
first stop of the collection, which takes the whole list, must wait for
the place. With "full" 70,000 routines are readied beside the mark,
more than the list holds: the collector takes what the list holds,
which waits for the place, and reads every stack; the program finds
afterwards what each of those routines made. Each place also runs alone
on two and on four processors, where the program only has to end well.

usage: check_rootnote.py compiler build qemu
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
expected = b"ok gcrootnote\n"
env = dict(os.environ)
for name in ("PASLANG_GC", "PASLANG_GCSTRESS", "PASLANG_GCPOISON", "PASLANG_GCAUDIT", "PASLANG_GCVERIFY",
             "PASLANG_GCWORKERS", "PASLANG_ASYNCPREEMPTOFF"):
    env.pop(name, None)
# Two processors: one runs the collection and the other the routine
# beside it, so nobody but the monitor looks at the poller. And no
# signal that asks the program's own threads to yield while the
# debugger holds them: QEMU's stub reports each signal of the program
# as a stop of its own.
held = dict(env, PASLANG_MAXPROCS="2", PASLANG_ASYNCPREEMPTOFF="1")
gdb = ["gdb", "-batch", "-nx", "-q", "-ex", "set debuginfod enabled off",
       "-ex", "set pagination off", "-ex", "set language c"]
# the argument of the program, what the place is, who may be held
PLACES = (("fresh", "never used, read after the last stop of the mark", (b"monitor",)),
          ("used", "used before, read in the last stop of the mark", (b"monitor",)),
          ("cut", "read at the first stop of the collection", (b"monitor", b"idle")),
          ("full", "taken in the last stop of the mark with the list full", (b"monitor",)))


def check_batch(binary, target):
    """The owner can enter a collection before it schedules again (P845)."""
    text = binary.with_suffix(".s").read_text()
    batch = text.split("\nrt_globgetbatch:\n", 1)[1].split(".gb_done:", 1)[0]
    # The last spinning worker can have checked both queues after the
    # detach and before the publish. A singleton has nothing to publish.
    if target == "amd64":
        steps = ("call rt_unlock", "jz .gb_done", ".gb_put:", "movq 64(%rcx), %rcx",
                 "jnz .gb_put", "xchgl %eax, 20(%rbx)", "call rt_wakep")
    else:
        steps = ("bl rt_unlock", "cbz x3, .gb_done", ".gb_put:", "ldr x3, [x3, #64]",
                 "cbnz x3, .gb_put", "stlr w5, [x7]", "dmb ish", "bl rt_wakep")
    remainder = batch
    for step in steps:
        _, found, remainder = remainder.partition(step + "\n")
        if not found:
            raise SystemExit(f"check_rootnote {target}: missing batch publication step {step}")
    if batch.count(steps[5]) != 1 or batch.count(steps[-1]) != 1:
        raise SystemExit(f"check_rootnote {target}: expected one publication and wake per batch")


def native(binary, place):
    process = subprocess.Popen([*gdb, "-ex", "source scripts/inject_rootnote.py", "--args", str(binary), place,
                                "held"],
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
        process = subprocess.Popen([*qemu, "-g", str(endpoint), str(binary), place, "held"], env=held,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
        out = b""
        try:
            deadline = time.monotonic() + 10
            while not endpoint.exists():
                if process.poll() is not None or time.monotonic() >= deadline:
                    raise SystemExit("check_rootnote: QEMU did not open its GDB socket")
                time.sleep(0.01)
            r = subprocess.run([*gdb, str(binary), "-ex", f"target remote {endpoint}",
                                "-ex", "source scripts/inject_rootnote.py"],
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
    binary = build / f"gcrootnote-gdb-{target}"
    subprocess.run([compiler, "-target", target, "-Fu", str(build if target == "amd64" else build / "a64"),
                    "-o", str(binary), "testdata/gcrootnote.paslang"], check=True, timeout=300)
    runner = [] if target == "amd64" else qemu
    check_batch(binary, target)
    # Exercise the original two-processor gate with forced stack moves
    # as well as the uninstrumented and debugger-held runs below.
    verified = dict(env, PASLANG_MAXPROCS="2", PASLANG_GCVERIFY="1")
    r = subprocess.run([*runner, str(binary)], stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, env=verified, timeout=120)
    if r.returncode != 0 or r.stdout != expected:
        raise SystemExit(f"check_rootnote {target}: GC verification ended {r.returncode}: {r.stdout[-400:]!r}")
    for place in ("", *(p[0] for p in PLACES)):
        for procs in ("2", "4"):
            r = subprocess.run([*runner, str(binary), *([place] if place else [])], stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, env=dict(env, PASLANG_MAXPROCS=procs), timeout=120)
            if r.returncode != 0 or r.stdout != expected:
                raise SystemExit(f"check_rootnote {target}: alone on {procs} processors the program "
                                 f"{('with ' + place) if place else 'with no place'} ended {r.returncode} "
                                 f"and said {r.stdout[-400:]!r}")
    kinds = []
    for place, words, who in PLACES:
        out, said, status = (native if target == "amd64" else guest)(binary, place)
        if b"rootnote: held" in out:
            raise SystemExit(f"check_rootnote {target} {place}: the collector read its list of routines with a "
                             f"place taken and not yet written ({words}): "
                             f"{said.decode(errors='replace')[-600:]}")
        kind = [k for k in who if b"rootnote: released " + k + b"\n" in out]
        if not kind:
            raise SystemExit(f"check_rootnote {target} {place}: no thread was held inside its note and let go: "
                             f"{out.decode(errors='replace')[-2000:]}")
        if status == "timeout":
            raise SystemExit(f"check_rootnote {target} {place}: the program did not end after the thread wrote "
                             f"its place ({words})")
        if expected not in said or status not in (None, 0) or b"exited with code" in said:
            raise SystemExit(f"check_rootnote {target} {place}: with a thread held inside its note "
                             f"({words}) the program said {said[-400:]!r}")
        kinds.append(f"{place} {kind[0].decode()}")
    print(f"ok rootnote {target} (each place alone on 2 and 4 processors, and with a thread held between "
          f"taking a place of the list and writing it: {', '.join(kinds)})", flush=True)
