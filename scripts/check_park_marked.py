#!/usr/bin/env python3
# This file is part of paslang's tests.
# Copyright (C) 2027 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later. See COPYING.

"""A routine that WaitPush or WaitFront marked keeps its mark wherever it stops
before ParkMarked (P925)."""

from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

SCRIPTS = Path(__file__).resolve().parent
MODES = ("calls", "loop", "copy", "clock", "turn", "stack", "collect", "kernel", "woken")
# Without signals a loop that calls nothing stops for nobody.
SIGNAL_ONLY = {"loop"}


def run(launch, program, mode, procs, env):
    got = subprocess.run([*launch, program, mode, "6"], capture_output=True, timeout=120,
                         env=os.environ | {"PASLANG_MAXPROCS": str(procs)} | env)
    if (got.returncode, got.stdout, got.stderr) != (0, b"ok\n", b""):
        raise RuntimeError(f"{program.name} {mode} with {procs} P and {env}: {got.returncode}, "
                           f"{got.stdout!r}, {got.stderr!r}")


def main():
    compiler, build, qemu = map(lambda value: Path(value).resolve(), sys.argv[1:])
    plain = {}
    off = {"PASLANG_ASYNCPREEMPTOFF": "1"}
    hard = {"PASLANG_GCVERIFY": "1", "PASLANG_GCSTRESS": "3", "PASLANG_GCPOISON": "1"}
    with TemporaryDirectory(prefix="park-marked-", dir=build) as temp, ThreadPoolExecutor(6) as pool:
        jobs = []
        for target in ("amd64", "arm64"):
            native = target == "amd64"
            binary = Path(temp) / target
            launch = [] if native else [qemu, "-cpu", "cortex-a53"]
            units = build if native else build / "a64"
            subprocess.run([compiler, "-target", target, "-cpu", "base", "-Fu", units,
                            "-o", binary, SCRIPTS / "fixtures/park_marked.paslang"], check=True)
            for env in (plain, off, hard):
                for mode in MODES:
                    if env is off and mode in SIGNAL_ONLY:
                        continue
                    for procs in (1, 4):
                        jobs.append(pool.submit(run, launch, binary, mode, procs, env))
        for job in jobs:
            job.result()
    print(f"ok park marked ({len(jobs)} runs: the mark kept at a call, a signal, a long copy, a "
          "read of the clock, a turn given, a stack that moves, a collection and a system call, "
          "and a wake that comes meanwhile, on amd64 and arm64)")


if __name__ == "__main__":
    main()
