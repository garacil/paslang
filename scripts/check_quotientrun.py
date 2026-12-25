#!/usr/bin/env python3
"""Check packed exact division, ordered addition and checked remainders (P884)."""
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

import os
import re
import struct
import subprocess
import sys
from pathlib import Path


SOURCE = Path("testdata/quotientrun.paslang")


def word(i):
    return ((i + (1 << 63)) & ((1 << 64) - 1)) - (1 << 63)


def bits(x):
    return struct.unpack("=q", struct.pack("=d", x))[0]


def expected():
    data = [(j % 23 - 13) * 0.125 for j in range(16389)]

    def sweep(first, last, bias, use_index):
        j, k, shift = 42, 43, 44
        total = -0.5
        for j in range(first, last + 1):
            k = word(j + bias)
            shift = j if use_index else bias
            product = word(k * word(k - 1))
            # The product of consecutive integers remains even after wrapping.
            divisor = word((product // 2 + shift) * 2 - 191)
            total += data[j] / float(divisor)
        return f"{bits(total)} {j} {k} {shift}"

    for n in range(23):
        yield sweep(3, 2 + n, 2, True)
        yield sweep(7, 6 + n, 16383, False)
    yield sweep(0, 16383, 16383, True)
    yield sweep(0, 16384, 3, False)
    yield sweep(0, 31, 16384, True)
    yield sweep(0, 31, -8, False)
    yield sweep(0, 31, (1 << 63) - 1, False)
    yield str(bits(float("-inf")))
    large = carried = 1.0
    for j in range(32):
        large += data[j] / float(j * 999999999 + 1)
        carried += data[j] / float((j + 10) * j + 1)
    yield str(bits(large))
    yield str(bits(carried))
    for j in range(32):
        data[6] += data[j] / float(j + 1)
    yield str(bits(data[6]))


def inspect(path, packed):
    assembly = path.read_text()
    for name in ("sweep", "sum", "atzero", "overlap", "carried", "wide"):
        match = re.search(rf"^p_f\.\d+_\d+_{name}:\n(.*?)^\s*\.cfi_endproc$", assembly, re.M | re.S)
        if not match:
            sys.exit(f"{path}: missing {name}")
        code = match[1]
        expect = packed and name in ("sweep", "sum", "atzero")
        if ("vdivpd " in code) != expect:
            sys.exit(f"{path}: incorrect vectorization of {name}")
        if expect:
            block = code.split("vdivpd ", 1)[1].split("vzeroupper", 1)
            if len(block) != 2 or block[0].count("vaddsd ") != 4 or "vaddpd " in block[0]:
                sys.exit(f"{path}: lost ordered addition in {name}")
            if "vcvtdq2pd " not in code or "rt_boundsfail" not in code:
                sys.exit(f"{path}: missing conversion or checked scalar path in {name}")


def run(program, runner):
    env = dict(os.environ, PASLANG_MAXPROCS="1")
    result = subprocess.run([*runner, program], capture_output=True, text=True, timeout=60, env=env, check=True)
    actual, wanted = result.stdout.splitlines(), list(expected())
    if actual != wanted:
        for i, (got, want) in enumerate(zip(actual, wanted), 1):
            if got != want:
                sys.exit(f"{program} output {i}: got {got}, expected {want}")
        sys.exit(f"{program}: got {len(actual)} output lines, expected {len(wanted)}")
    line = next(i for i, text in enumerate(SOURCE.read_text().splitlines(), 1) if "sum := sum + Data[j]" in text)
    for mode, index in (("below", -1), ("above", 19)):
        result = subprocess.run([*runner, program, mode], capture_output=True, text=True, timeout=60, env=env)
        error = f"index {index} out of range [0..18] at line {line}"
        if result.returncode != 1 or error not in result.stderr:
            sys.exit(f"{program} {mode}: exit {result.returncode}, expected {error!r}, got {result.stderr!r}")


def main():
    cc, build, arm_units, qemu = sys.argv[1:]
    out = Path(build) / "quotientrun"
    out.mkdir(parents=True, exist_ok=True)
    for target, cpu in (("amd64", "base"), ("amd64", "avx2"), ("amd64", "avx+avx2"), ("arm64", "base"), ("arm64", "max")):
        arm = target == "arm64"
        runner = [qemu, "-cpu", "cortex-a53" if cpu == "base" else "max"] if arm else []
        cmd = [cc, "-target", target, "-cpu", cpu, "-inline", "0", "-Fu", arm_units if arm else build]
        for mode in (("", "-debug", "-checkptr") if cpu == "avx+avx2" else ("",)):
            program = out / f"{target}-{cpu}{mode}"
            subprocess.run([*cmd, *([mode] if mode else []), "-o", program, SOURCE], check=True)
            inspect(program.with_suffix(".s"), cpu == "avx+avx2" and not mode)
            if not cpu.endswith("avx2") or "avx2" in Path("/proc/cpuinfo").read_text().split():
                run(program, runner)
    print("ok ordered quotients (rounding, signs, tails, overflow, aliases, recurrence and bounds)")


if __name__ == "__main__":
    main()
