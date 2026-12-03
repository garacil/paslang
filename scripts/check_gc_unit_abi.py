#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check generation selection for current and mixed object files."""
import re
import subprocess
import sys
import tempfile
from pathlib import Path


def main():
    compiler, build, qemu = map(Path.resolve, map(Path, sys.argv[1:]))
    with tempfile.TemporaryDirectory(dir=build) as temp:
        root = Path(temp)
        unit = root / "captureunit.paslang"
        unit.write_text("""unit captureunit;
interface
procedure Work;
implementation
var done: WaitGroup;
procedure Receive(S: string; N: Integer);
begin
  if Length(S) <> N then Halt(1);
  done.Done;
end;
procedure Work;
begin
  done.Add(1);
  pas Receive('unit', 4);
  done.Wait;
end;
end.
""")
        source = root / "mixed.paslang"
        source.write_text("program mixed; uses captureunit, pasheap;\n"
                          "begin Work; WriteLn(Ord(GenEnabled)); end.\n")
        for arch in ("amd64", "arm64"):
            units = build if arch == "amd64" else build / "a64"
            driver = [compiler, "-target", arch, "-cpu", "base", "-Fu", units]
            runner = [] if arch == "amd64" else [qemu, "-cpu", "cortex-a53"]
            objcopy = "objcopy" if arch == "amd64" else "aarch64-linux-gnu-objcopy"
            subprocess.run([*driver, "-c", "-o", root / "captureunit", unit], cwd=root, check=True)
            assembly = (root / "captureunit.s").read_text()
            marker = re.search(r'^\.section (pasgcunits\w+),"a"$', assembly, re.M)
            if marker is None:
                raise RuntimeError(f"{arch} unit lacks a versioned barrier marker")
            for name, expected in (("current", b"1\n"), ("mixed", b"0\n")):
                if name == "mixed":
                    subprocess.run([objcopy, "--rename-section",
                                    f"{marker[1]}=pasgcunits", "captureunit.o"],
                                   cwd=root, check=True)
                program = root / name
                subprocess.run([*driver, "-Fu", root, "-o", program, source],
                               cwd=root, check=True)
                output = subprocess.check_output([*runner, program], cwd=root, timeout=30)
                if output != expected:
                    raise RuntimeError(f"{arch} {name} selected {output!r}, expected {expected!r}")
            print(f"ok {arch} current and mixed GC unit markers")


if __name__ == "__main__":
    main()
