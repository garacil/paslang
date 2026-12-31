#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""Two busy workers do not stay on one CPU while another allowed one is free (P910).

Linux can leave them there for a whole run when the affinity mask takes
few CPUs of each cache. The program keeps two workers busy. This check
puts all its threads on one CPU, gives the mask back and looks at the
processor field of each thread. The monitor has to separate the workers
and keep the mask. With one allowed CPU it has to leave the mask alone.
The two CPUs come from different caches when the machine has them, since
inside one cache the kernel usually separates the workers by itself.

usage: check_workerspread.py compiler build qemu
"""

import os
import subprocess
import sys
import time
from pathlib import Path

compiler, build = sys.argv[1], Path(sys.argv[2])
qemu = sys.argv[3:]
if not qemu:
    raise SystemExit(__doc__)
out_dir = build / "workerspread-tests"
out_dir.mkdir(parents=True, exist_ok=True)
LIMIT = 10


def cache_of(cpu):
    found = ""
    for index in sorted(Path(f"/sys/devices/system/cpu/cpu{cpu}/cache").glob("index*")):
        try:
            found = (index / "shared_cpu_list").read_text()
        except OSError:
            pass
    return found


def cpu_pair():
    cpus = sorted(os.sched_getaffinity(0))
    for cpu in cpus[1:]:
        if cache_of(cpu) != cache_of(cpus[0]):
            return cpus[0], cpu
    return (cpus[0], cpus[1]) if len(cpus) > 1 else None


def threads(pid):
    """thread id -> (state, CPU, ticks)"""
    found = {}
    for task in os.listdir(f"/proc/{pid}/task"):
        try:
            field = Path(f"/proc/{pid}/task/{task}/stat").read_text().rsplit(")", 1)[1].split()
        except OSError:
            continue
        found[int(task)] = field[0], int(field[36]), int(field[11]) + int(field[12])
    return found


def set_masks(pid, cpus):
    for task in threads(pid):
        os.sched_setaffinity(task, cpus)


def masks(pid):
    return {task: os.sched_getaffinity(task) for task in threads(pid)}


def keeps(pid, cpus):
    """The monitor changes a mask for some microseconds while it moves a worker."""
    for _ in range(50):
        if all(mask == cpus for mask in masks(pid).values()):
            return True
        time.sleep(0.01)
    return False


def check(name, command, pair):
    both, one = set(pair), {pair[0]}
    process = subprocess.Popen(command, env=dict(os.environ, PASLANG_MAXPROCS="2"), stdin=subprocess.PIPE,
                               stdout=subprocess.PIPE, preexec_fn=lambda: os.sched_setaffinity(0, both))
    try:
        if process.stdout.readline() != b"ready\n":
            raise SystemExit(f"check_workerspread {name}: the program did not start")
        # The second worker's thread can start after both routines have run.
        for _ in range(30):
            set_masks(process.pid, one)
            before = threads(process.pid)
            time.sleep(1)
            after = threads(process.pid)
            busy = [task for task in after if after[task][2] - before.get(task, after[task])[2] >= 5]
            if len(busy) == 2 and all(after[task][1] == pair[0] for task in busy):
                break
        if len(busy) != 2 or any(after[task][1] != pair[0] for task in busy):
            raise SystemExit(f"check_workerspread {name}: expected two busy workers on CPU {pair[0]}, got {before} {after}")
        if not keeps(process.pid, one):
            raise SystemExit(f"check_workerspread {name}: a mask of one CPU changed: {masks(process.pid)}")
        set_masks(process.pid, both)
        start = time.monotonic()
        apart = 0
        while apart < 5:
            now = threads(process.pid)
            apart = apart + 1 if len({now[task][1] for task in busy}) == 2 else 0
            if time.monotonic() - start > LIMIT:
                raise SystemExit(f"check_workerspread {name}: both workers stayed on one CPU for {LIMIT} s")
            time.sleep(0.02)
        taken = time.monotonic() - start
        if not keeps(process.pid, both):
            raise SystemExit(f"check_workerspread {name}: a mask was not given back: {masks(process.pid)}")
        out, _ = process.communicate(b"stop\n", timeout=60)
        if process.returncode != 0 or out != b"ok\n":
            raise SystemExit(f"check_workerspread {name}: {process.returncode} {out!r}")
        return taken
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()


pair = cpu_pair()
for target in ("amd64", "arm64"):
    units = build if target == "amd64" else build / "a64"
    runner = [] if target == "amd64" else list(qemu)
    for flags in ([], ["-debug"], ["-cpu", "base"]):
        name = f"workerspread-{target}" + "".join(flags).replace("-cpu", "-")
        binary = out_dir / name
        subprocess.run([compiler, "-target", target, "-Fu", str(units), *flags, "-o", str(binary),
                        "testdata/workerspread.paslang"], check=True, timeout=300)
        if pair is None:
            print(f"ok {name} compiles (one CPU allowed, nothing to separate)", flush=True)
            continue
        taken = check(name, [*runner, str(binary)], pair)
        print(f"ok {name} (two busy workers left CPU {pair[0]} in {taken:.2f} s and kept their mask)", flush=True)
