#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the P886 controlled schedule, then exercise the same binary under contention."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


def controlled(binary, runner):
    args = ["gdb", "-nx", "-q", "-batch", "-ex", "set debuginfod enabled off",
            "-ex", "set confirm off", "-ex", "set language c", str(binary)]
    with tempfile.TemporaryDirectory(prefix="gc-stop-") as tmp:
        guest = None
        try:
            if runner:
                sock = Path(tmp) / "gdb.sock"
                guest = subprocess.Popen([*runner, "-g", sock, binary])
                deadline = time.monotonic() + 15
                while not sock.exists():
                    if guest.poll() is not None or time.monotonic() > deadline:
                        raise SystemExit("QEMU did not open its GDB socket")
                    time.sleep(0.01)
                args.extend(["-ex", f"target remote {sock}"])
            else:
                args.extend(["-ex", "starti"])
            p = subprocess.run([*args, "-ex", "source scripts/inject_gc_stop.py"],
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
            if p.returncode or b"ok collector generations" not in p.stdout.splitlines():
                raise SystemExit(p.stdout.decode(errors="replace"))
            print(binary.name, "ok collector generations")
        finally:
            if guest is not None:
                if guest.poll() is None:
                    guest.kill()
                guest.wait()


if __name__ == "__main__":
    if len(sys.argv) < 4:
        raise SystemExit("usage: check_gc_stop.py compiler build qemu")
    compiler, directory, *qemu = sys.argv[1:]
    env = {k: v for k, v in os.environ.items() if not k.startswith("PASLANG_")}
    stress = dict(env, PASLANG_GCSTRESS="3", PASLANG_GCVERIFY="1", PASLANG_GCPOISON="1")
    for target, cpu in (("amd64", "base"), ("amd64", "native"), ("arm64", "base"), ("arm64", "max")):
        units = Path(directory)
        runner = []
        if target == "arm64":
            units /= "a64"
            runner = [*qemu, "-cpu", "cortex-a53" if cpu == "base" else "max"]
        binary = Path(directory) / f"gc-stop-{target}-{cpu}"
        subprocess.run([compiler, "-target", target, "-cpu", cpu, "-Fu", units, "-o", binary,
                        "testdata/condstarve.paslang"], check=True)
        controlled(binary, runner)
        for settings in (env, stress):
            out = subprocess.check_output([*runner, binary], env=settings, timeout=240)
            if out != Path("testdata/condstarve.out").read_bytes():
                raise SystemExit(f"{binary} unexpected output {out!r}")
