#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check signed quotient sharing and the boundaries of its lifetime (P902)."""
from pathlib import Path
import re
import subprocess
import sys


def pair(n, d):
    q, r = divmod(abs(n), d)
    return (-q, -r) if n < 0 else (q, r)


def expected():
    for n in [-(1 << 63), *range(-151, 152), (1 << 63) - 1]:
        q, r = pair(n, 75)
        a, b = pair(n, 7)
        x, y = pair(n ^ 127, 75)
        slot = r * 1024 + q
        yield f"{slot} {slot} {a + b + (n & 31)} {a - b} {q + y} {r + x} {r + x} {q + b} {r + q if n < 0 else 0} {b - a}"
    yield "610"
    yield "-1"
    yield "1034"


def inspect(path, arm):
    assembly = path.read_text()
    product = r"^  smulh " if arm else r"^  imulq %\w+$"
    for name in ("slot", "chosen", "reverse", "branch", "bound", "first", "last", "changed", "different"):
        match = re.search(rf"^p_f\.\d+_\d+_{name}:\n(.*?)^\s*\.cfi_endproc$", assembly, re.M | re.S)
        if not match:
            sys.exit(f"{path}: missing {name}")
        count = len(re.findall(product, match[1], re.M))
        wanted = 2 if name in ("changed", "different") else 1
        if count != wanted:
            sys.exit(f"{path}: {name} has {count} high products, expected {wanted}")


def main():
    cc, build, arm_units, qemu = sys.argv[1:]
    out = Path(build) / "divrem"
    out.mkdir(parents=True, exist_ok=True)
    lines = Path("testdata/divrem.paslang").read_text().splitlines()
    line = next(i for i, text in enumerate(lines, 1) if "data[index]" in text)
    wanted = ("\n".join(expected()) + "\n").encode()
    for target, cpu in (("amd64", "base"), ("amd64", "native"), ("arm64", "base"), ("arm64", "max")):
        arm = target == "arm64"
        runner = [qemu, "-cpu", "cortex-a53" if cpu == "base" else "max"] if arm else []
        for flags in (["-inline", "0"], []):
            exe = out / f"{target}-{cpu}-{'plain' if flags else 'default'}"
            subprocess.run([cc, "-target", target, "-cpu", cpu, *flags, "-Fu", arm_units if arm else build,
                            "-o", exe, "testdata/divrem.paslang"], check=True)
            actual = subprocess.check_output([*runner, exe], timeout=30)
            if actual != wanted:
                sys.exit(f"{exe}: wrong signed quotient, remainder or side effects")
            for arg, error in (("bounds", "index 2 out of range [0..1]"), ("zero", "integer divide by zero")):
                run = subprocess.run([*runner, exe, arg], capture_output=True, timeout=30, text=True)
                if run.returncode != 1 or f"{error} at line {line}" not in run.stderr:
                    sys.exit(f"{exe} {arg}: exit {run.returncode}, {run.stderr}")
            if flags:
                inspect(exe.with_suffix(".s"), arm)
    print("ok shared quotient, signed arithmetic, assignments, aliases and calls")


if __name__ == "__main__":
    main()
