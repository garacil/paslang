#!/usr/bin/env python3
"""Check signed integer to Double instruction selection and rounding (P773)."""
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

import re
import subprocess
import sys
from pathlib import Path


def routine(assembly, path, name):
    match = re.search(rf"^p_f\.\d+_\d+_{name}:\n(.*?)^\s*\.cfi_endproc$", assembly,
                      re.MULTILINE | re.DOTALL)
    if not match:
        sys.exit(f"{path}: missing routine {name}")
    return match[1]


def verify(path, cpu, arm):
    assembly = path.read_text()
    for name in ("fromregister", "fromstack", "fromglobal", "fromfield", "fromindex",
                 "frompointer", "fromalias", "fromcall", "neighbors", "fullpool"):
        body = routine(assembly, path, name)
        pattern = r"^  scvtf d\d+, x\d+$" if arm else r"^  (v?cvtsi2sd\w*) (.+)$"
        conversions = list(re.finditer(pattern, body, re.MULTILINE))
        if len(conversions) != (2 if name in ("neighbors", "fullpool") else 1):
            sys.exit(f"{path}: wrong number of signed conversions in {name}")
        if arm:
            continue
        vex = cpu in ("avx", "v3")
        for index, ins in enumerate(conversions):
            parts = ins[2].rsplit(", ", 2 if vex else 1)
            if ins[1] != ("vcvtsi2sdq" if vex else "cvtsi2sdq") or len(parts) != (3 if vex else 2):
                sys.exit(f"{path}: incorrect encoding for {name}: {ins[0].strip()}")
            source, dest = parts[0], parts[-1]
            prior = body[:ins.start()]
            clear = re.search(rf"^  (?:xorps|xorpd|pxor) {dest}, {dest}\n\Z", prior, re.MULTILINE)
            if vex:
                merge = parts[1]
                same_clear = prior.endswith(f"  vxorps {dest}, {dest}, {dest}\n")
                saturated = name == "fullpool" and index == 1
                if merge == dest and not (same_clear and saturated):
                    sys.exit(f"{path}: {name} has a merge dependency on {dest}")
                if (same_clear or clear) and not saturated:
                    sys.exit(f"{path}: redundant register clear before {name}'s VEX conversion")
                if name in ("neighbors", "fullpool") and merge != dest:
                    # In these straight-line expressions every earlier SIMD result
                    # is a computed scalar. Reading it as the merge source adds a
                    # dependency on a value independent of the integer operand.
                    if re.search(rf", {merge}$", prior, re.MULTILINE):
                        sys.exit(f"{path}: {name} merges from a busy register {merge}")
            elif not clear:
                sys.exit(f"{path}: {name}'s SSE2 conversion depends on the old {dest}")
            if name in ("fromstack", "fromglobal", "fromfield", "fromindex", "frompointer") and "(" not in source:
                sys.exit(f"{path}: {name} still loads the integer separately")
            if name == "fromregister" and source != "%rdi":
                sys.exit(f"{path}: {name} still copies the incoming integer")


def main():
    cc, build, arm_units, qemu = sys.argv[1:]
    out = Path(build) / "signedtodouble"
    out.mkdir(parents=True, exist_ok=True)
    for target, cpu in (("amd64", "base"), ("amd64", "v2"), ("amd64", "avx"),
                        ("amd64", "v3"), ("arm64", "base"), ("arm64", "max")):
        arm = target == "arm64"
        binary = out / f"{target}-{cpu}"
        command = [cc, "-target", target, "-cpu", cpu, "-inline", "0", "-Fu", arm_units if arm else build]
        source = "testdata/signedtodouble.paslang"
        subprocess.run([*command, "-o", binary, source], check=True)
        verify(binary.with_suffix(".s"), cpu, arm)
        # Inspect the explicit x86 levels on every host. The base and the
        # individual AVX extension exercise the two paths at run time.
        if not arm and (cpu in ("v2", "v3") or
                        (cpu == "avx" and "avx" not in Path("/proc/cpuinfo").read_text().split())):
            continue
        runner = [qemu, "-cpu", "cortex-a53" if cpu == "base" else "max"] if arm else []
        programs = [binary]
        if cpu == "base":
            checked = out / f"{target}-checkptr"
            subprocess.run([*command, "-checkptr", "-o", checked, source], check=True)
            path = checked.with_suffix(".s")
            if not re.search(r"^  (?:call|bl) rt_ptrchk$", routine(path.read_text(), path, "frompointer"), re.M):
                sys.exit(f"{path}: missing checked pointer access in frompointer")
            programs.append(checked)
        for program in programs:
            result = subprocess.run([*runner, program], text=True, capture_output=True, timeout=60, check=True)
            if result.stdout != "ok signed to Double\n":
                sys.exit(f"{program}: unexpected output {result.stdout!r}")
    print("ok signed integer to Double (SSE2, AVX, arm64)")


if __name__ == "__main__":
    main()
