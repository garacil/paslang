#!/usr/bin/env python3
"""Check binary64 addition order, bounds, stack movement and loop code (P774)."""
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

import os
import re
import struct
import subprocess
import sys
from pathlib import Path


SOURCE = Path("testdata/orderedsum.paslang")
BOTTOM = -13
TOP = 2077
PATTERN = (2**63 - 1, 2**53 + 1, -2**63, 3,
           -2**53 - 3, 2**53 + 2, -1, 37,
           -2**53 - 1, 2**53 + 3, 1, -39,
           -2**53 - 2, 7, 2**53 - 1, -17)


def bits(value):
    return struct.unpack("=q", struct.pack("=d", value))[0]


def expected():
    data = [PATTERN[i % len(PATTERN)] for i in range(TOP - BOTTOM + 1)]

    def fold(start, length, seed):
        for number in data[start:start + length]:
            seed += float(number)
        return bits(seed)

    for chunk in range(3):
        for tail in range(24):
            length = chunk * 1024 + tail
            last = BOTTOM + 4 + length if length else 83
            yield f"{fold(5, length, -0.5)} {last}"
    full = fold(0, len(data), 0.25)
    yield f"{full} {TOP}"
    yield str(full)
    yield str(full)
    total = 0.0
    for i in range(16):
        total += float(bits(total) if i == 6 else data[i])
    yield str(bits(total))
    yield str(bits(float(sum(range(6)) + sum(100 - i for i in range(6, 16)))))


def check_run(program, runner):
    run = [*runner, program]
    env = dict(os.environ, PASLANG_MAXPROCS="1")
    got = subprocess.run(run, capture_output=True, text=True, timeout=60, env=env, check=True)
    lines = got.stdout.splitlines()
    want = list(expected())
    if lines != want:
        for i, (actual, required) in enumerate(zip(lines, want), 1):
            if actual != required:
                sys.exit(f"{program} output {i}: got {actual}, expected {required}")
        sys.exit(f"{program}: got {len(lines)} output lines, expected {len(want)}")
    position = SOURCE.read_text().splitlines().index("    sum := sum + Data[i];") + 1
    for arg, index in (("below", BOTTOM - 1), ("above", TOP + 1)):
        got = subprocess.run([*run, arg], capture_output=True, text=True, timeout=60, env=env)
        error = f"index {index} out of range [{BOTTOM}..{TOP}] at line {position}"
        if got.returncode != 1 or error not in got.stderr:
            sys.exit(f"{program} {arg}: exit {got.returncode}, expected {error!r}, got {got.stderr!r}")


def check_shape(path, arm):
    assembly = path.read_text()
    for name in ("sweep", "cooperative"):
        match = re.search(rf"^p_f\.\d+_\d+_{name}:\n(.*?)^\s*\.cfi_endproc$", assembly, re.M | re.S)
        if not match:
            sys.exit(f"{path}: missing {name}")
        code = match[1]
        asynchronous = re.search(rf"^\.section pasasync\.p_f\.\d+_\d+_{name},", assembly, re.M)
        if bool(asynchronous) != (name == "sweep"):
            sys.exit(f"{path}: wrong preemption mode for {name}")
        # A cooperative run polls after at most 1024 elements. A signal
        # can stop Sweep inside the group, so it needs no outer chunk.
        if ("1023" in code) != (name == "cooperative"):
            sys.exit(f"{path}: wrong chunk limit for {name}")
        labels = {m[1]: m.end() for m in re.finditer(r"^(\.L\d+):$", code, re.M)}
        branch = r"^  (?:b(?:\.\w+)?|j\w+) (\.L\d+)$"
        conversion = r"^  scvtf " if arm else r"^  v?cvtsi2sdq "
        addition = r"^  fadd " if arm else r"^  v?addsd "
        for jump in re.finditer(branch, code, re.M):
            start = labels.get(jump[1])
            if start is None or start >= jump.start():
                continue
            body = code[start:jump.start()]
            if re.search(branch, body, re.M):
                continue
            if len(re.findall(conversion, body, re.M)) != 8 or len(re.findall(addition, body, re.M)) != 8:
                continue
            if "%rbp" in body or "[x29" in body:
                sys.exit(f"{path}: {name} reloads its frame in the unrolled loop")
            break
        else:
            sys.exit(f"{path}: {name} lacks an eight-element scalar loop with a single backedge")


def main():
    cc, build, arm_units, qemu = sys.argv[1:]
    out = Path(build) / "orderedsum"
    out.mkdir(parents=True, exist_ok=True)
    for target, cpu in (("amd64", "base"), ("amd64", "native"), ("arm64", "base"), ("arm64", "max")):
        arm = target == "arm64"
        runner = [qemu, "-cpu", "cortex-a53" if cpu == "base" else "max"] if arm else []
        command = [cc, "-target", target, "-cpu", cpu, "-inline", "0", "-Fu", arm_units if arm else build]
        for mode in (("", "-debug", "-checkptr") if cpu == "base" else ("",)):
            program = out / f"{target}-{cpu}{mode}"
            subprocess.run([*command, *([mode] if mode else []), "-o", program, SOURCE], check=True)
            check_run(program, runner)
            if not mode:
                check_shape(program.with_suffix(".s"), arm)
    print("ok ordered scalar sums (bits, remainders, aliases, bounds, stack move and preemption)")


if __name__ == "__main__":
    main()
