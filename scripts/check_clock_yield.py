#!/usr/bin/env python3
# This file is part of paslang's tests.
# Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later. See COPYING.

"""A loop that reads the clock, or calls the runtime all the time, leaves the
only P to the routines that wait for it (P924)."""

from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory

SCRIPTS = Path(__file__).resolve().parent
# Milliseconds of CPU for 60 wakes 1 ms apart, 15 turns without a timer and
# 15 wakes beside a loop of short runtime calls. They take some 60, 150 and
# 200. Until 1.3.260 they took forever without signals and 900 or more.
LIMITS = {"clock": 1000, "flag": 1000, "concat": 600, "receive": 600}


def run(launch, program, mode, procs, **env):
    got = subprocess.run([*launch, program, mode], capture_output=True, timeout=60,
                         env=os.environ | {"PASLANG_MAXPROCS": str(procs)} | env)
    if got.returncode or got.stderr:
        raise RuntimeError(f"{program.name} {mode} with {procs} P: {got.returncode}, "
                           f"{got.stdout!r}, {got.stderr!r}")
    return got.stdout


def check_cost(launch, program, mode, **env):
    # The signals of the last two modes land where chance takes them.
    costs = []
    for _ in range(3):
        costs.append(int(run(launch, program, mode, 1, **env)))
        if costs[-1] <= LIMITS[mode]:
            return
    raise RuntimeError(f"{program.name} {mode}: {costs} ms of CPU, limit {LIMITS[mode]}")


def without_vdso(binary, native, link_variant):
    # As if the kernel had given no vDSO: the read makes a system call and
    # looks at the same two requests.
    asm = binary.with_suffix(".s").read_text()
    start = asm.index("\nrt_nanotime:\n")
    finish = asm.index("\n.nt_look:\n", start)
    old, new = (("  movq rt_vdsocgt(%rip), %rax\n", "  xorl %eax, %eax\n") if native else
                ("  cbz x9, .nt_sys\n", "  b .nt_sys\n"))
    if asm[start:finish].count(old) != 1:
        raise RuntimeError(f"{binary.name}: clock marker missing or ambiguous")
    program = binary.with_name(binary.name + "-syscall")
    link_variant(binary, program, "" if native else "aarch64-linux-gnu-",
                 asm[:start] + asm[start:finish].replace(old, new) + asm[finish:])
    return program


def main():
    compiler, build, qemu = map(lambda value: Path(value).resolve(), sys.argv[1:])
    link_variant = runpy.run_path(str(SCRIPTS / "check_cpu_affinity.py"))["link_variant"]
    off = {"PASLANG_ASYNCPREEMPTOFF": "1"}
    hard = {"PASLANG_GCVERIFY": "1", "PASLANG_GCSTRESS": "3", "PASLANG_GCPOISON": "1"}
    with TemporaryDirectory(prefix="clock-yield-", dir=build) as temp, ThreadPoolExecutor(4) as pool:
        jobs = []
        for target in ("amd64", "arm64"):
            native = target == "amd64"
            binary = Path(temp) / target
            launch = [] if native else [qemu, "-cpu", "cortex-a53"]
            units = build if native else build / "a64"
            subprocess.run([compiler, "-target", target, "-cpu", "base", "-Fu", units,
                            "-o", binary, SCRIPTS / "fixtures/clock_yield.paslang"], check=True)
            for program in (binary, without_vdso(binary, native, link_variant)):
                for mode in ("clock", "flag"):
                    jobs.append(pool.submit(check_cost, launch, program, mode, **off))
            for mode in ("concat", "receive"):
                jobs.append(pool.submit(check_cost, launch, binary, mode))
            for procs in (1, 3):
                jobs.append(pool.submit(run, launch, binary, "values", procs, **hard))
            # With one P nobody else can take the lock or wake the routine.
            for mode in ("marked", "held"):
                jobs.append(pool.submit(run, launch, binary, mode, 1))
        for job in jobs:
            job.result()
    print("ok clock yield (timers and turns beside a loop on the clock, with and without the "
          "vDSO, loops of short runtime calls, values kept, the mark of a wait kept, and "
          "no turn given by a routine with a lock, on amd64 and arm64)")


if __name__ == "__main__":
    main()
