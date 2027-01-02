#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A stop of the collector does not wait for a CPU that others use (P893, P918).

The program has two threads, one that collects without pause, marking with
the program stopped, and one that never stops by itself. Other processes
crowd one of its two CPUs. When the worker is there the collector has to
bring it to its own CPU, and when the collector is there the stopped
worker has to bring it. All masks must be as before at the end, and with
one allowed CPU no thread may be moved.

The collector must also be brought when all the other workers sleep,
because they are idle or because there are more of them than CPUs, and
then they do not wait for a stop awake. A timer wakes the monitor for
that. With PASLANG_ASYNCPREEMPTOFF=1 the program gets no signal and makes
no timer, and the monitor looks at its own pace. The first stop of a
program is watched as well. And a worker must be brought while it makes a thread.
That thread inherits a narrowed mask in some of the runs and has to
correct it.

Then a program with four busy workers counts the early cycles of a small
heap. They do not pay there, so a few have to be enough to end them. Under
emulation the workers allocate too slowly for that rule to apply: there
only the sums of the program are checked.

usage: check_stuckstop.py compiler build qemu
"""

import functools
import os
import platform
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
SILENT = 10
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


def confine(pid, cpus):
    """A move under way gives the mask of before back, and the thread that moves another
    can wait long for a crowded CPU. Ask until all the threads have kept the mask."""
    began = time.monotonic()
    while time.monotonic() - began < LIMIT:
        set_masks(pid, cpus)
        time.sleep(0.1)
        if all(mask == cpus for mask in masks(pid).values()):
            return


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


def crowd(cpu, count=CROWD, nice=0):
    def place():
        os.sched_setaffinity(0, {cpu})
        os.nice(nice)
    return [subprocess.Popen([sys.executable, "-I", "-c", "while True: pass"], preexec_fn=place) for _ in range(count)]


def start(command, procs, both, **more):
    return subprocess.Popen(command, env=dict(os.environ, PASLANG_MAXPROCS=procs, PASLANG_GC_BACKGROUND="0", **more),
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, preexec_fn=lambda: os.sched_setaffinity(0, both))


def end(processes):
    for one in processes:
        if one.poll() is None:
            one.kill()
            one.wait()


def beside(run):
    """This script leaves the two CPUs of a case, its third argument, when it has others. On
    the crowded one it can wait between the two masks it gives a thread, which cannot leave
    that CPU meanwhile."""
    @functools.wraps(run)
    def case(name, command, pair, *args, **more):
        allowed = os.sched_getaffinity(0)
        os.sched_setaffinity(0, allowed - set(pair) or allowed)
        try:
            return run(name, command, pair, *args, **more)
        finally:
            os.sched_setaffinity(0, allowed)
    return case


def timers(pid):
    """The POSIX timers of a process, None when the kernel does not list them."""
    try:
        return sum(line.startswith("ID:") for line in Path(f"/proc/{pid}/timers").read_text().splitlines())
    except OSError:
        return None


@beside
def check(name, command, pair, procs="2", awake=True, **more):
    """awake: a stopped worker waits awake, and both kinds of thread have to be brought.
    Otherwise only the collector, more often than by chance. The questions are few, for
    each one wakes the main thread, which then watches the next stop."""
    crowded, both = pair[0], set(pair)
    process = start(command, procs, both, **more)
    others = []
    try:
        if process.stdout.readline() != b"ready\n":
            raise SystemExit(f"check_stuckstop {name}: the program did not start")
        others = crowd(crowded)
        # One CPU for all: nowhere to go.
        confine(process.pid, {crowded})
        first = ask(process, b"count")
        time.sleep(0.5)
        last = ask(process, b"count")
        if last[0] <= first[0]:
            raise SystemExit(f"check_stuckstop {name}: no collection on one CPU")
        if first[1:3] != last[1:3] or not keeps(process.pid, {crowded}):
            raise SystemExit(f"check_stuckstop {name}: a thread with one CPU was moved: {first} {last}")
        began = time.monotonic()
        turn = 0
        seen = last
        while (seen[1] == last[1] or seen[2] == last[2]) if awake else seen[2] - last[2] < SILENT:
            if time.monotonic() - began > LIMIT:
                raise SystemExit(f"check_stuckstop {name}: in {LIMIT} s and {seen[0] - last[0]} collections the stops "
                                 f"brought {seen[1] - last[1]} workers and {seen[2] - last[2]} collectors, "
                                 f"{timers(process.pid)} timers")
            # Put one thread on the crowded CPU and let it leave. The
            # program says which one collects.
            set_masks(process.pid, both)
            busy = running(process.pid) if awake else [seen[3]]
            if busy:
                os.sched_setaffinity(busy[turn % len(busy)], {crowded})
                os.sched_setaffinity(busy[turn % len(busy)], both)
            turn += 1
            time.sleep(0.02)
            if awake or turn % 10 == 0:
                seen = ask(process, b"count")
        taken = time.monotonic() - began
        made, quiet = timers(process.pid), more.get("PASLANG_ASYNCPREEMPTOFF") == "1"
        if made is not None and (quiet and made != 0 or not quiet and not awake and made != 1):
            raise SystemExit(f"check_stuckstop {name}: {made} timers")
        # The program sets and reads its own mask while threads are moved,
        # five times at least and until one was moved meanwhile.
        before, asked, began = seen, 0, time.monotonic()
        while awake and (asked < 5 or seen[1] == before[1] and time.monotonic() - began < LIMIT):
            seen = ask(process, b"own")
            if not seen:
                raise SystemExit(f"check_stuckstop {name}: own mask, exit {process.wait(10)}")
            asked += 1
        if awake and seen[1] == before[1]:
            raise SystemExit(f"check_stuckstop {name}: no thread was moved beside the program's own calls")
        confine(process.pid, both)
        time.sleep(0.2)
        if not keeps(process.pid, both):
            raise SystemExit(f"check_stuckstop {name}: a mask was not given back: {masks(process.pid)}")
        out, _ = process.communicate(b"stop\n", timeout=60)
        if process.returncode != 0 or not out.endswith(b"\nok\n"):
            raise SystemExit(f"check_stuckstop {name}: {process.returncode} {out!r}")
        return taken, seen[1] - last[1], seen[2] - last[2]
    finally:
        end([process, *others])


@beside
def beginning(name, command, pair):
    """The first stop of a program is watched like the others. It marks a long list with the
    program stopped. The kernel can move the collector first, so not every run shows it.
    The other CPU is never idle."""
    both = set(pair)
    others = crowd(pair[0]) + crowd(pair[1], 1, 19)
    process = None
    began = time.monotonic()
    runs = 0
    try:
        while time.monotonic() - began < LIMIT:
            process = start([*command, str(pair[0])], "2", both, PASLANG_GC="off")
            if process.stdout.readline() != b"ready 0\n":
                raise SystemExit(f"check_stuckstop {name}: the program collected before it was asked to")
            out, _ = process.communicate(b"\n", timeout=60)
            words = out.split()
            if process.returncode != 0 or len(words) != 3 or words[0] != b"1" or words[2] != b"ok":
                raise SystemExit(f"check_stuckstop {name}: {process.returncode} {out!r}")
            runs += 1
            if words[1] != b"0":
                return runs
        raise SystemExit(f"check_stuckstop {name}: no first stop of {runs} brought its collector")
    finally:
        end([*others, *([process] if process else [])])


@beside
def maker(name, command, pair, emulated, **more):
    """A worker is brought while it makes a thread, which corrects the mask it inherits.
    The kernel can move that worker first, so not every run shows it. The other CPU is
    never idle, for an idle one takes a thread at once. The emulator seldom leaves the
    worker between the two calls that change its mask, and there a move is enough."""
    both = set(pair)
    others = crowd(pair[0]) + crowd(pair[1], 1, 19)
    process = None
    began = time.monotonic()
    runs = moved = 0
    try:
        while time.monotonic() - began < LIMIT:
            process = start(command, "3", both, **more)
            collections, narrowed, inherited, brought = (int(word) for word in process.stdout.readline().split())
            if not keeps(process.pid, both):
                raise SystemExit(f"check_stuckstop {name}: after a mask of {inherited} CPUs: {masks(process.pid)}")
            out, _ = process.communicate(b"\n", timeout=60)
            if process.returncode != 0 or out != b"ok\n":
                raise SystemExit(f"check_stuckstop {name}: {process.returncode} {out!r}")
            runs += 1
            moved += collections != 0 and brought != 0
            narrow = narrowed and inherited == 1
            if moved and (narrow or emulated and time.monotonic() - began > LIMIT / 4):
                return runs, moved, narrow
        raise SystemExit(f"check_stuckstop {name}: in {runs} runs the stops brought {moved} workers that made a thread "
                         f"and none of those threads found a narrow mask")
    finally:
        end([*others, *([process] if process else [])])


def early(name, command, emulated):
    """The fewest early cycles of some runs. Other work on the machine can add some. A run
    lasts some milliseconds, so wait for that work to pass before another one."""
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
        time.sleep(0.5)
    raise SystemExit(f"check_stuckstop {name}: {best} early cycles, expected {EARLY} at most")


cpus = sorted(os.sched_getaffinity(0))
root = os.getenv("PASLANG_ARM64_SYSROOT", "/usr/aarch64-linux-gnu")
for target in ("amd64", "arm64"):
    units = build if target == "amd64" else build / "a64"
    runner = [] if target == "amd64" else list(qemu)
    cross = target == "arm64" and platform.machine() not in ("arm64", "aarch64")
    libraries = out_dir / target
    libraries.mkdir(exist_ok=True)
    subprocess.run(["aarch64-linux-gnu-gcc" if cross else "cc", "-Wall", "-Wextra", "-O2", "-pthread", "-fPIC", "-shared",
                    "testdata/stuckmaker_fixture.c", "-o", str(libraries / "libstuckmaker.so"), "-ldl"], check=True, timeout=60)
    for flags in ([], ["-debug"], ["-cpu", "base"]):
        built = {}
        for program in ("stuckstop", "earlypace", "stuckmaker"):
            name = f"{program}-{target}" + "".join(flags).replace("-cpu", "-")
            built[program] = name, out_dir / name
            subprocess.run([compiler, "-target", target, "-Fu", str(units), "-Fl", str(libraries), *flags, "-o", str(out_dir / name),
                            f"testdata/{program}.paslang"], check=True, timeout=300)
        name, binary = built["stuckstop"]
        if len(cpus) < 2:
            print(f"ok {name} compiles (one CPU allowed, nowhere to go)", flush=True)
        else:
            taken, workers, collectors = check(name, [*runner, str(binary)], (cpus[0], cpus[1]))
            print(f"ok {name} ({workers} workers and {collectors} collectors left a crowded CPU in {taken:.2f} s "
                  f"and kept their mask)", flush=True)
            taken, _, collectors = check(name + " alone", [*runner, str(binary), "alone"], (cpus[0], cpus[1]), awake=False)
            print(f"ok {name} alone ({collectors} collectors in {taken:.2f} s)", flush=True)
            taken, _, collectors = check(name + " without signals", [*runner, str(binary), "alone"], (cpus[0], cpus[1]), awake=False,
                                         PASLANG_ASYNCPREEMPTOFF="1")
            print(f"ok {name} without signals ({collectors} collectors in {taken:.2f} s, no timer)", flush=True)
            taken, _, collectors = check(name + " with six workers", [*runner, str(binary)], (cpus[0], cpus[1]), "6", awake=False)
            print(f"ok {name} with six workers ({collectors} collectors in {taken:.2f} s)", flush=True)
            runs = beginning(name + " begin", [*runner, str(binary), "begin"], (cpus[0], cpus[1]))
            print(f"ok {name} begin (the first stop brought its collector in {runs} runs)", flush=True)
            name, binary = built["stuckmaker"]
            if cross:
                command, more = [*runner, "-L", root, "-E", f"LD_LIBRARY_PATH={libraries}", str(binary)], {}
            else:
                command, more = [*runner, str(binary)], {"LD_LIBRARY_PATH": str(libraries)}
            runs, moved, narrow = maker(name, command, (cpus[0], cpus[1]), target != "amd64", **more)
            print(f"ok {name} ({moved} of {runs} workers brought while they made a thread, "
                  f"{'a' if narrow else 'no'} narrow mask corrected)", flush=True)
        name, binary = built["earlypace"]
        if len(cpus) < 4:
            print(f"ok {name} compiles (fewer than four CPUs)", flush=True)
        else:
            print(f"ok {name} ({early(name, [*runner, str(binary)], bool(runner))} early cycles)", flush=True)
