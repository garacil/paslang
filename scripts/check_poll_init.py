#!/usr/bin/env python3
# This file is part of paslang's tests.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later. See COPYING.

"""Exercise cold startup, simultaneous first poll waits and failed initialization."""

import os
from pathlib import Path
import re
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory

SCRIPTS = Path(__file__).resolve().parent


def check_run(launch, binary, mode, procs, fatal=False):
    got = subprocess.run([*launch, binary, mode], capture_output=True, timeout=30,
                         env=os.environ | {"PASLANG_MAXPROCS": str(procs)})
    if fatal:
        success = (got.returncode == 1 and b"epoll" in got.stderr and not got.stdout)
    else:
        success = (got.returncode, got.stdout, got.stderr) == (0, b"", b"")
    if not success:
        raise RuntimeError(f"{binary.name} {mode} with {procs} Ps: {got.returncode}, "
                           f"{got.stdout!r}, {got.stderr!r}")


def check_failures(binary, target, launch, link_variant):
    # Make the kernel reject each creation or control in turn. A failed
    # epoll_create1 gets invalid flags, eventfd2 invalid flags, and epoll_ctl
    # an invalid operation. Each new executable changes one argument only.
    native = target == "amd64"
    prefix = "" if native else "aarch64-linux-gnu-"
    asm = binary.with_suffix(".s").read_text()
    start = asm.index("\nrt_ioinit:\n")
    finish = asm.index("\nrt_now:\n", start)
    init = asm[start:finish]
    if native:
        instruction = r"  movl \$(291|290|233), %eax\n  syscall\n"
        create, counter, control = "291", "290", "233"
    else:
        instruction = r"  mov x8, #(20|19|21)\n  svc #0\n"
        create, counter, control = "20", "19", "21"
    calls = list(re.finditer(instruction, init))
    expected = [create, create, counter, control, control]
    if sorted(call[1] for call in calls) != sorted(expected):
        raise RuntimeError(f"{target}: missing poller setup syscall")
    for index, call in enumerate(calls):
        register = (("%rdi" if call[1] == create else "%rsi") if native else
                    ("x0" if call[1] == create else "x1"))
        reject = f"  movq $-1, {register}\n" if native else f"  mov {register}, #-1\n"
        offset = start + call.start()
        program = binary.with_name(f"{target}-failure-{index}")
        link_variant(binary, program, prefix, asm[:offset] + reject + asm[offset:])
        check_run(launch, program, "failure", 1, fatal=True)


def main():
    compiler, build, qemu = map(lambda value: Path(value).resolve(), sys.argv[1:])
    link_variant = runpy.run_path(str(SCRIPTS / "check_cpu_affinity.py"))["link_variant"]
    with TemporaryDirectory(prefix="poll-init-", dir=build) as temp:
        for target in ("amd64", "arm64"):
            native = target == "amd64"
            binary = Path(temp) / target
            launch = [] if native else [qemu, "-cpu", "cortex-a53"]
            units = build if native else build / "a64"
            subprocess.run([compiler, "-target", target, "-cpu", "base", "-Fu", units,
                            "-o", binary, SCRIPTS / "fixtures/poll_init.paslang"], check=True)
            for procs in (1, 4):
                for mode in ("cold", "timer", "sockets", "closed"):
                    check_run(launch, binary, mode, procs)
            check_failures(binary, target, launch, link_variant)
            print(f"{target}: cold startup, first timer and concurrent socket waits, "
                  "closed standard descriptors and all five poller setup failures")


if __name__ == "__main__":
    main()
