#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A stop of the collector does not wait for a CPU that others use (P893).

The program has two threads, one that collects without pause, marking with
the program stopped, and one that never stops by itself. Other processes
crowd one of its two CPUs. When the worker is there the collector has to
bring it to its own CPU, and when the collector is there the stopped
worker has to bring it. All masks must be as before at the end, and with
one allowed CPU no thread may be moved.

Then a program with four busy workers counts the early cycles of a small
heap. They do not pay there, so a few have to be enough to end them. Under
emulation the workers allocate too slowly for that rule to apply: there
only the sums of the program are checked.

usage: check_stuckstop.py compiler build qemu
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
out_dir = build / "stuckstop-tests"
out_dir.mkdir(parents=True, exist_ok=True)
LIMIT = 30
CROWD = 3
EARLY = 9


def ticks(pid):
    """thread id -> CPU ticks"""
    found = {}
    for task in os.listdir(f"/proc/{pid}/task"):
        try:
            field = Path(f"/proc/{pid}/task/{task}/stat").read_text().rsplit(")", 1)[1].split()
        except OSError:
            continue
        found[int(task)] = int(field[11]) + int(field[12])
    return found


def set_masks(pid, cpus):
    for task in ticks(pid):
        os.sched_setaffinity(task, cpus)


def masks(pid):
    return {task: os.sched_getaffinity(task) for task in ticks(pid)}


def keeps(pid, cpus):
    """A mask changes for some microseconds while a thread is moved."""
    for _ in range(50):
        if all(mask == cpus for mask in masks(pid).values()):
            return True
        time.sleep(0.01)
    return False


def ask(process, line):
    process.stdin.write(line + b"\n")
    process.stdin.flush()
    return [int(word) for word in process.stdout.readline().split()]


def running(pid):
    """The threads that want a CPU now. The routines change threads."""
    found = []
    for task in ticks(pid):
        try:
            state = Path(f"/proc/{pid}/task/{task}/stat").read_text().rsplit(")", 1)[1].split()[0]
        except OSError:
            continue
        if state == "R":
            found.append(task)
    return sorted(found)


def check(name, command, pair):
    crowded, both = pair[0], set(pair)
    process = subprocess.Popen(command, env=dict(os.environ, PASLANG_MAXPROCS="2", PASLANG_GC_BACKGROUND="0"), stdin=subprocess.PIPE,
                               stdout=subprocess.PIPE, preexec_fn=lambda: os.sched_setaffinity(0, both))
    others = []
    try:
        if process.stdout.readline() != b"ready\n":
            raise SystemExit(f"check_stuckstop {name}: the program did not start")
        others = [subprocess.Popen([sys.executable, "-I", "-c", "while True: pass"],
                                   preexec_fn=lambda: os.sched_setaffinity(0, {crowded})) for _ in range(CROWD)]
        # One CPU for all: nowhere to go. A move under way can give the
        # mask of before back once.
        set_masks(process.pid, {crowded})
        time.sleep(0.05)
        set_masks(process.pid, {crowded})
        time.sleep(0.05)
        first = ask(process, b"count")
        time.sleep(0.5)
        last = ask(process, b"count")
        if last[0] <= first[0]:
            raise SystemExit(f"check_stuckstop {name}: no collection on one CPU")
        if first[1:] != last[1:] or not keeps(process.pid, {crowded}):
            raise SystemExit(f"check_stuckstop {name}: a thread with one CPU was moved: {first} {last}")
        start = time.monotonic()
        turn = 0
        seen = last
        while seen[1] == last[1] or seen[2] == last[2]:
            if time.monotonic() - start > LIMIT:
                raise SystemExit(f"check_stuckstop {name}: in {LIMIT} s and {seen[0] - last[0]} collections the stops "
                                 f"brought {seen[1] - last[1]} workers and {seen[2] - last[2]} collectors")
            # Put one thread on the crowded CPU and let it leave.
            set_masks(process.pid, both)
            busy = running(process.pid)
            if busy:
                os.sched_setaffinity(busy[turn % len(busy)], {crowded})
                os.sched_setaffinity(busy[turn % len(busy)], both)
            turn += 1
            time.sleep(0.02)
            seen = ask(process, b"count")
        taken = time.monotonic() - start
        # The program sets and reads its own mask while threads are moved.
        before = seen
        for _ in range(5):
            seen = ask(process, b"own")
            if not seen:
                raise SystemExit(f"check_stuckstop {name}: own mask, exit {process.wait(10)}")
        if seen[1] == before[1]:
            raise SystemExit(f"check_stuckstop {name}: no thread was moved beside the program's own calls")
        set_masks(process.pid, both)
        time.sleep(0.05)
        set_masks(process.pid, both)
        time.sleep(0.2)
        if not keeps(process.pid, both):
            raise SystemExit(f"check_stuckstop {name}: a mask was not given back: {masks(process.pid)}")
        out, _ = process.communicate(b"stop\n", timeout=60)
        if process.returncode != 0 or not out.endswith(b"\nok\n"):
            raise SystemExit(f"check_stuckstop {name}: {process.returncode} {out!r}")
        return taken, seen[1] - last[1], seen[2] - last[2]
    finally:
        for one in [process, *others]:
            if one.poll() is None:
                one.kill()
                one.wait()


def early(name, command, emulated):
    """The fewest early cycles of some runs. Other work on the machine can add some."""
    best = 0
    for _ in range(10):
        run = subprocess.run(command, env=dict(os.environ, PASLANG_MAXPROCS="4"), capture_output=True, timeout=120)
        if run.returncode != 0:
            raise SystemExit(f"check_stuckstop {name}: {run.returncode} {run.stdout!r} {run.stderr!r}")
        cycles = int(run.stdout)
        if emulated:
            return cycles
        if cycles > 0 and (best == 0 or cycles < best):
            best = cycles
        if 0 < best <= EARLY:
            return best
    raise SystemExit(f"check_stuckstop {name}: {best} early cycles, expected {EARLY} at most")


cpus = sorted(os.sched_getaffinity(0))
for target in ("amd64", "arm64"):
    units = build if target == "amd64" else build / "a64"
    runner = [] if target == "amd64" else list(qemu)
    for flags in ([], ["-debug"], ["-cpu", "base"]):
        built = {}
        for program in ("stuckstop", "earlypace"):
            name = f"{program}-{target}" + "".join(flags).replace("-cpu", "-")
            built[program] = name, out_dir / name
            subprocess.run([compiler, "-target", target, "-Fu", str(units), *flags, "-o", str(out_dir / name),
                            f"testdata/{program}.paslang"], check=True, timeout=300)
        name, binary = built["stuckstop"]
        if len(cpus) < 2:
            print(f"ok {name} compiles (one CPU allowed, nowhere to go)", flush=True)
        else:
            taken, workers, collectors = check(name, [*runner, str(binary)], (cpus[0], cpus[1]))
            print(f"ok {name} ({workers} workers and {collectors} collectors left a crowded CPU in {taken:.2f} s "
                  f"and kept their mask)", flush=True)
        name, binary = built["earlypace"]
        if len(cpus) < 4:
            print(f"ok {name} compiles (fewer than four CPUs)", flush=True)
        else:
            print(f"ok {name} ({early(name, [*runner, str(binary)], bool(runner))} early cycles)", flush=True)
