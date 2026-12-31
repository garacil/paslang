#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""A program that holds little does not grow to the minimum heap (P911).

The first cycles come before the 4 MiB goal while the heap is small and
the cycles are cheap. Checked here: what the spans and, on this machine,
the process take at their peak; that the blocks, globals and nodes kept
across those cycles stay whole, also with several Ps, poisoned and
verified cycles; that dear cycles space themselves out; that a policy
the user set is left alone; that a lone thread makes no futex call for
each cycle; and that the words of the collector that threads write stay
a cache line away from those that all of them read.

usage: check_smallheap.py compiler build qemu
"""

import os
import re
import shutil
import subprocess
import sys
import threading
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

compiler, build = sys.argv[1], Path(sys.argv[2])
qemu = sys.argv[3:]
if not qemu:
    raise SystemExit(__doc__)
out_dir = build / "smallheap-tests"
out_dir.mkdir(parents=True, exist_ok=True)
MIB = 1 << 20
FIRST = 98304
LIMIT = 120


def run(name, command, *args, native=False, **settings):
    """The three figures of the program and its peak resident bytes."""
    env = {key: value for key, value in os.environ.items() if not key.startswith("PASLANG_")}
    env.update(settings)
    process = subprocess.Popen([*command, *args], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    # A program that hangs ends here with an empty line.
    watch = threading.Timer(LIMIT, process.kill)
    watch.start()
    try:
        line = process.stdout.readline()
        if not re.fullmatch(rb"\d+ \d+ \d+\n", line):
            raise SystemExit(f"check_smallheap {name} {args} {settings}: {line!r}, {process.wait(60)}")
        resident = 0
        if native:
            status = Path(f"/proc/{process.pid}/status").read_text()
            resident = int(re.search(r"VmHWM:\s+(\d+) kB", status).group(1)) * 1024
        process.communicate(b"\n", timeout=60)
        if process.returncode != 0:
            raise SystemExit(f"check_smallheap {name} {args} {settings}: exit {process.returncode}")
        return (*map(int, line.split()), resident)
    finally:
        watch.cancel()
        if process.poll() is None:
            process.kill()
            process.wait()


def futex_calls(name, binary, native):
    """The futex calls of a run with one P, or None without strace."""
    env = dict(os.environ, PASLANG_MAXPROCS="1")
    log = out_dir / (name + ".calls")
    if native:
        if shutil.which("strace") is None:
            return None
        command = ["strace", "-f", "-o", str(log), "-e", "trace=futex", str(binary)]
    else:
        command = [*qemu, "-strace", "-D", str(log), str(binary)]
    done = subprocess.run([*command, "garbage", "1500"], env=env, input=b"\n", stdout=subprocess.PIPE,
                          timeout=300)
    if done.returncode != 0:
        raise SystemExit(f"check_smallheap {name}: exit {done.returncode} under the tracer")
    calls = log.read_text(errors="replace").count("futex(")
    log.unlink()
    return calls, int(done.stdout.split()[0])


def check_lines(name, binary):
    """The linker keeps the space between the groups of collector words."""
    place = {}
    for line in subprocess.run(["nm", str(binary)], check=True, capture_output=True, text=True).stdout.splitlines():
        field = line.split()
        if len(field) == 3 and field[2].startswith("v_pasheap."):
            place[field[2].removeprefix("v_pasheap.")] = int(field[0], 16)
    # The last word of a group and the first of the next, in memory order.
    for last, first in (("gcrootnoted", "gcrootn"), ("gcrootn", "gcpchannelmark"), ("gcpsmallread", "mbase"),
                        ("mlastscan", "mmarkjob"), ("mmarkjob", "mmarkactive"), ("mmarkdone", "mshlock"),
                        ("mshend", "mshcount"), ("mshcount", "maplo"), ("auditblocks", "probestaticwrites"),
                        ("capturedglobals", "shadelock")):
        if place[first] - place[last] < 72:
            raise SystemExit(f"check_smallheap {name}: {last} and {first} are {place[first] - place[last]} bytes apart")


def check(target, flags):
    """One build of the program: every run of it, and the line to print."""
    native = target == "amd64"
    units = build if native else build / "a64"
    name = f"smallheap-{target}" + "".join(flags).replace("-cpu", "-")
    binary = out_dir / name
    subprocess.run([compiler, "-target", target, "-Fu", str(units), *flags, "-o", str(binary),
                    "testdata/gcsmallheap.paslang"], check=True, timeout=300)
    command = [str(binary)] if native else [*qemu, str(binary)]
    check_lines(name, binary)

    cycles, peak, _, resident = run(name, command, "garbage", "3000", native=native, PASLANG_MAXPROCS="1")
    if cycles < 50 or peak > MIB:
        raise SystemExit(f"check_smallheap {name}: {cycles} cycles, spans of {peak} bytes at the peak")
    if resident > 2 * MIB:
        raise SystemExit(f"check_smallheap {name}: {resident} bytes resident at the peak")

    for settings in ({"PASLANG_MAXPROCS": "4"}, {"PASLANG_GCPOISON": "1"}, {"PASLANG_GCVERIFY": "1"},
                     {"PASLANG_GCPOISON": "1", "PASLANG_MAXPROCS": "1"}, {"PASLANG_GCSTRESS": "3"}):
        for mode in "garbage", "globals":
            run(name, command, mode, "600", **settings)

    floor = run(name, command, "tight", "200000", PASLANG_MAXPROCS="1")[2]
    if floor <= FIRST:
        raise SystemExit(f"check_smallheap {name}: dear cycles did not space out, still {floor} bytes")
    for mode, settings in (("set", {}), ("env", {"PASLANG_GC": "200"}), ("env", {"PASLANG_GC": "off"})):
        cycles = run(name, command, mode, PASLANG_MAXPROCS="1", **settings)[0]
        if cycles:
            raise SystemExit(f"check_smallheap {name} {mode} {settings}: {cycles} cycles below the minimum heap")

    traced = futex_calls(name, binary, native)
    if traced and traced[0] * 8 > traced[1]:
        raise SystemExit(f"check_smallheap {name}: {traced[0]} futex calls in {traced[1]} cycles of a lone thread")
    calls = f"{traced[0]} futex calls in {traced[1]} cycles" if traced else "no strace"
    return f"ok {name} (spans {peak >> 10} KiB at the peak, dear cycles from {floor >> 10} KiB, {calls})"


builds = [(target, flags) for target in ("amd64", "arm64") for flags in ([], ["-debug"], ["-cpu", "base"])]
with ThreadPoolExecutor(min(len(builds), len(os.sched_getaffinity(0)))) as pool:
    for text in pool.map(lambda one: check(*one), builds):
        print(text, flush=True)
