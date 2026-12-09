#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check optional GC poller rollback and recovery with a real RLIMIT_NOFILE."""

import os
from pathlib import Path
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory


def overlap_binary(binary, target):
    """Stop the GC inside its reservation until the first timer enters setup."""
    native = target == "amd64"
    if native:
        reserve = """  cmpq $0, v_gcgate(%rip)
  jne 2f
  movq $1, v_gcgate(%rip)
1:
  pause
  cmpq $1, v_gcgate(%rip)
  je 1b
2:
"""
        mandatory = """  movq $3, %rcx
  cmpl $0, rt_iolock(%rip)
  je 1f
  movq $2, %rcx
1:
  movq %rcx, v_gcgate(%rip)
"""
    else:
        address = "  adrp x12, v_gcgate\n  add x12, x12, :lo12:v_gcgate\n"
        reserve = address + """  ldar x9, [x12]
  cbnz x9, 2f
  mov x9, #1
  stlr x9, [x12]
1:
  yield
  ldar x9, [x12]
  cmp x9, #1
  b.eq 1b
2:
"""
        mandatory = address + """  adrp x9, rt_iolock
  add x9, x9, :lo12:rt_iolock
  ldar w9, [x9]
  cmp w9, #0
  mov x9, #2
  cinc x9, x9, eq
  stlr x9, [x12]
"""
    assembly = binary.with_suffix(".s").read_text()
    start = assembly.index("\nrt_coordfd:\n")
    timer = assembly.index("\nrt_ioinit:\n", start) + len("\nrt_ioinit:\n")
    call = "  call .ii_init\n" if native else "  bl .ii_init\n"
    pause = assembly.index(call, start, timer)
    patched = assembly[:pause] + reserve + assembly[pause:timer] + mandatory + assembly[timer:]
    variant = binary.with_name("overlap")
    helper = Path(__file__).with_name("check_cpu_affinity.py")
    runpy.run_path(str(helper))["link_variant"](binary, variant, "" if native else "aarch64-linux-gnu-", patched)
    return variant


def main():
    compiler, target, build, *runner = sys.argv[1:]
    build = Path(build).resolve()
    units = build if target == "amd64" else build / "a64"
    fixture = Path(__file__).resolve().parent / "fixtures" / "gc_poll_resources.paslang"
    with TemporaryDirectory(dir=build) as temp:
        binary = Path(temp) / "gc_poll_resources"
        subprocess.run([compiler, "-target", target, "-cpu", "base", "-Fu", units,
                        "-o", binary, fixture], check=True)
        overlap = overlap_binary(binary, target)
        for program, slots in [(binary, str(n)) for n in range(5)] + [(overlap, "race")]:
            result = subprocess.run([*runner, program, slots], stdin=subprocess.DEVNULL,
                                    capture_output=True, timeout=30,
                                    env=os.environ | {"PASLANG_MAXPROCS": "2"})
            if result.returncode or result.stdout or result.stderr:
                sys.exit(f"{target}, {slots} spare descriptors: exit {result.returncode}, "
                         f"stdout {result.stdout!r}, stderr {result.stderr!r}")
    print(f"{target}: GC continues and recovers with 0 through 4 spare descriptors and a competing timer")


if __name__ == "__main__":
    main()
