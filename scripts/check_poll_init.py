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


def check_busy_queue(binary, target, launch, link_variant):
    # Disable only the monitor's fallback poll. The scheduler must
    # service a ready descriptor even with a nonempty local queue.
    asm = binary.with_suffix(".s").read_text()
    start = asm.index("\n.sm_poll_io:\n") + len("\n.sm_poll_io:\n")
    finish = asm.index("\n.sm_chk:\n", start)
    if asm[start:finish].count("rt_netpoll0") != 1:
        raise RuntimeError(f"{target}: missing monitor poll")
    program = binary.with_name(f"{target}-busy")
    prefix = "" if target == "amd64" else "aarch64-linux-gnu-"
    link_variant(binary, program, prefix, asm[:start] + asm[finish:])
    check_run(launch, program, "busy", 1)


def check_hand_off(binary, target, launch, link_variant):
    # P917. An M that finds one event keeps its routine, wakes no other M
    # and counts on the monitor if that routine runs for long.
    asm = binary.with_suffix(".s").read_text()
    native = target == "amd64"
    prefix = "" if native else "aarch64-linux-gnu-"

    def change(text, old, new):
        if text.count(old) != 1:
            raise RuntimeError(f"{target}: hand-off marker missing or ambiguous: {old!r}")
        return text.replace(old, new)

    def run(name, text, mode, procs, expected):
        program = binary.with_name(f"{target}-{name}")
        link_variant(binary, program, prefix, text)
        got = subprocess.run([*launch, program, mode], capture_output=True, timeout=120,
                             env=os.environ | {"PASLANG_MAXPROCS": str(procs)})
        if (got.returncode, got.stdout, got.stderr) != (expected, b"", b""):
            raise RuntimeError(f"{target} {name} with {procs} Ps expected {expected}, "
                               f"got {got.returncode}, {got.stderr!r}")

    # Stop with status 7 where a hand-off wakes nobody. Requests whose two
    # ends compute 50 us never get there, nor do those that come 150 us
    # apart even if such a run counted as short. Short ones one after the
    # other do, with room for a busy machine or an emulator in both limits.
    stop = ("  movl $7, %edi\n  jmp rt_exit\n" if native else "  mov x0, #7\n  b rt_exit\n")
    stopped = change(asm, "\n.ph_keep:\n", "\n.ph_keep:\n" + stop)
    start = asm.index("\nrt_pollran:\n")
    finish = asm.index("\n.ph_keep:\n", start)
    body = asm[start:finish]
    run_limit, gap_limit = ((("  cmpq $20000, %rax\n", "  cmpq $5000000, %rax\n"),
                             ("  addq $100000, %rdx\n", "  addq $5000000, %rdx\n")) if native else
                            (("  mov x12, #20000\n", "  movz x12, #76, lsl #16\n"),
                             ("  movz x12, #34464, lsl #0\n  movk x12, #1, lsl #16\n", "  movz x12, #76, lsl #16\n")))
    any_run = change(body, *run_limit)
    patient = change(asm, body, change(any_run, *gap_limit))
    for procs in (2, 4):
        run("long-runs", stopped, "long", procs, 0)
        run("far-apart", change(stopped, body, any_run), "sparse", procs, 0)
        run("short-runs", change(patient, "\n.ph_keep:\n", "\n.ph_keep:\n" + stop),
            "short-runs", procs, 7)
    # Take away the monitor's own look each 10 ms. Another connection and a
    # timer then depend on the M the monitor wakes.
    start = asm.index("\n.sm_look:\n") + len("\n.sm_look:\n")
    finish = asm.index("\n.sm_chk:\n", start)
    look = asm[start:finish]
    if look.count("rt_netpoll0") != 1:
        raise RuntimeError(f"{target}: missing monitor look")
    for procs in (2, 4):
        run("guard", change(patient, "\n.sm_look:\n" + look, "\n.sm_look:"), "guard", procs, 0)


def check_spin_budget(binary, target, launch, link_variant):
    # Enter the scheduler's actual budget selection with fixed inputs.
    # Return its count at the first iteration, before a search can find
    # work. This also covers one CPU with several runnable workers.
    asm = binary.with_suffix(".s").read_text()
    native = target == "amd64"
    prefix = "" if native else "aarch64-linux-gnu-"
    for cpus, waiters, expected in ((4, 0, 32), (4, 31, 32), (4, 32, 1),
                                    (4, 4800, 1), (1, 0, 1), (1, 32, 1)):
        if native:
            setup = (f"  movq ${cpus}, rt_bootcpus(%rip)\n"
                     f"  movq ${waiters}, rt_npollwait(%rip)\n  jmp .ml_spin\n")
            finish = "  movq %rbx, %rdi\n  jmp rt_exit\n"
        else:
            setup = ""
            for word, value in (("rt_bootcpus", cpus), ("rt_npollwait", waiters)):
                setup += (f"  adrp x9, {word}\n  add x9, x9, :lo12:{word}\n"
                          f"  mov x10, #{value}\n  str x10, [x9]\n")
            setup += "  b .ml_spin\n"
            finish = "  mov x0, x19\n  b rt_exit\n"
        entry = asm.index("\n_start:\n") + len("\n_start:\n")
        loop = asm.index("\n.ml_sp:\n") + len("\n.ml_sp:\n")
        code = asm[:entry] + setup + asm[entry:loop] + finish + asm[loop:]
        program = binary.with_name(f"{target}-spin-{cpus}-{waiters}")
        link_variant(binary, program, prefix, code)
        got = subprocess.run([*launch, program], capture_output=True, timeout=10)
        if (got.returncode, got.stdout, got.stderr) != (expected, b"", b""):
            raise RuntimeError(f"{target}, {cpus} CPUs, {waiters} waiters expected "
                               f"{expected} searches, got {got.returncode}, {got.stderr!r}")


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
                for mode in ("cold", "timer", "sockets", "closed", "unused", "short",
                             "short-runs", "long", "guard"):
                    # the guard needs a second P while the first computes
                    if procs > 1 or mode != "guard":
                        check_run(launch, binary, mode, procs)
            check_busy_queue(binary, target, launch, link_variant)
            check_failures(binary, target, launch, link_variant)
            check_spin_budget(binary, target, launch, link_variant)
            check_hand_off(binary, target, launch, link_variant)
            print(f"{target}: cold startup, first timer and concurrent socket waits, "
                  "closed descriptors, first stack after a short read, poller setup failures, busy queue progress, "
                  "spin budgets and hand-offs from the poller")


if __name__ == "__main__":
    main()
