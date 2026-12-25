#!/usr/bin/env python3
"""Check binary64 loops, calls, scan tails and exact fault locations (P884)."""
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

from pathlib import Path
import re
import subprocess
import sys


SOURCE = Path("testdata/realloops.paslang")


def check_code(path, wide):
    text = path.read_text()
    for name in ("find", "aboveonly", "rising", "inclusive", "stride"):
        fn = re.search(rf"^p_f\.\d+_\d+_{name}:\n(.*?)^\s*\.cfi_endproc$", text, re.M | re.S)
        if not fn:
            sys.exit(f"{path}: missing {name}")
        vector = "vcmppd " in fn[1]
        if vector != (wide and name != "stride"):
            sys.exit(f"{path}: wrong scan width in {name}")
        if vector and ("vmovmskpd " not in fn[1] or "vzeroupper" not in fn[1]):
            sys.exit(f"{path}: incomplete scan in {name}")


def check_run(program, runner):
    lines = SOURCE.read_text().splitlines()
    scan = lines.index("    while x >= data[j] do j := j + 1;") + 1
    root = lines.index("  Result := 2.0 * Sqrt(t);") + 1
    errors = {
        "below": f"index -1 out of range [0..8] at line {scan}",
        "above": f"index 9 out of range [0..8] at line {scan}",
        "empty": f"index 0 out of range [0..-1] at line {scan}",
        "negative": f"sqrt domain at line {root}",
    }
    cmd = [*runner, program]
    ok = subprocess.run(cmd, capture_output=True, timeout=60, check=True)
    if ok.stdout != b"ok real loops\n":
        sys.exit(f"{program}: unexpected output {ok.stdout!r}")
    for arg, error in errors.items():
        run = subprocess.run([*cmd, arg], capture_output=True, text=True, timeout=60)
        if run.returncode != 1 or error not in run.stderr:
            sys.exit(f"{program} {arg}: expected {error!r}, got {run.returncode} {run.stderr!r}")


def check_vectors(args, program, runner, wide, execute):
    cases = {
        "predicate": ("vmovmskpd ", {"scan"}, ("chain", "steps", "feedback", "othertest")),
        "realpacks": ("vsqrtpd ", {"plane", "space"}, ("dependent", "signed")),
    }
    for test, (op, eligible, rejected) in cases.items():
        binary = program.with_name(f"{test}-{program.name}")
        source = SOURCE.with_name(f"{test}.paslang")
        # Automatic unrolling exposes adjacent fields. In the predicate
        # fixture retain the callback to check the order of its effects.
        inline = [] if test == "realpacks" else ["-inline", "0"]
        subprocess.run([*args, *inline, "-o", binary, source], check=True)
        assembly = binary.with_suffix(".s").read_text()
        for name in sorted(eligible.union(rejected)):
            fn = re.search(rf"^p_f\.\d+_\d+_{name}:\n(.*?)^\s*\.cfi_endproc$", assembly, re.M | re.S)
            if not fn or (op in fn[1]) != (wide and name in eligible):
                sys.exit(f"{binary}: unexpected code for {name}")
            if name == "signed" and "rt_sqrtneg" not in fn[1]:
                sys.exit(f"{binary}: missing domain check on unproved input")
        if execute:
            result = subprocess.run([*runner, binary], capture_output=True, timeout=60, check=True)
            if result.stdout != source.with_suffix(".out").read_bytes():
                sys.exit(f"{binary}: wrong field, counter or early exit result")


def main():
    cc, build, arm_units, qemu = sys.argv[1:]
    out = Path(build) / "realloops"
    out.mkdir(parents=True, exist_ok=True)
    avx2 = "avx2" in Path("/proc/cpuinfo").read_text().split()
    for target, cpu in (("amd64", "base"), ("amd64", "native"), ("amd64", "avx+avx2"),
                        ("arm64", "base"), ("arm64", "max")):
        arm = target == "arm64"
        runner = [qemu, "-cpu", "cortex-a53" if cpu == "base" else "max"] if arm else []
        args = [cc, "-target", target, "-cpu", cpu, "-Fu", arm_units if arm else build]
        for mode in (("", "-debug", "-checkptr") if cpu in ("native", "max") else ("",)):
            program = out / f"{target}-{cpu}{mode}"
            subprocess.run([*args, "-inline", "0", *([mode] if mode else []), "-o", program, SOURCE], check=True)
            wide = cpu == "avx+avx2" or (cpu == "native" and avx2 and not mode)
            check_code(program.with_suffix(".s"), wide)
            execute = cpu != "avx+avx2" or avx2
            check_vectors([*args, *([mode] if mode else [])], program, runner, wide, execute)
            if execute:
                check_run(program, runner)
    print("ok real loops (ordered scans, calls, signed zero, NaN, rounding and fault locations)")


if __name__ == "__main__":
    main()
