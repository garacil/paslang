#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check generation selection for current and mixed object files."""
import os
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
        source.write_text("""program mixed;
uses captureunit, pasheap;
var buffer: array of Byte; cycles, i: Integer;
begin
  Work;
  if not GcConfigure(100, High(Integer)) then Halt(1);
  if GcCollect <> 1 then Halt(2);
  cycles := HeapStat(0);
  if not GcSetYoungTrigger(8192) then Halt(3);
  for i := 1 to 12 do
  begin
    SetLength(buffer, 65536 + i * 8192);
    buffer := nil;
  end;
  if (HeapStat(0) > cycles) <> GenEnabled then Halt(4);
  WriteLn(Ord(GenEnabled));
end.
""")
        for arch in ("amd64", "arm64"):
            units = build if arch == "amd64" else build / "a64"
            driver = [compiler, "-target", arch, "-cpu", "base", "-Fu", units]
            runner = [] if arch == "amd64" else [qemu, "-cpu", "cortex-a53"]
            objcopy = "objcopy" if arch == "amd64" else "aarch64-linux-gnu-objcopy"
            subprocess.run([*driver, "-c", "-o", root / "captureunit", unit], cwd=root, check=True)
            assembly = (root / "captureunit.s").read_text()
            marker = re.search(r'^\.section (pasgcunits\w+),"a"$', assembly, re.M)
            if marker is None or marker[1] == "pasgcunits3":
                raise RuntimeError(f"{arch} unit lacks the marker for complete inline stores")
            # pasgcunits3 can contain inlined assignments with no write barrier.
            original = (root / "captureunit.o").read_bytes()
            for name in (marker[1], "pasgcunits3", "pasgcunits"):
                expected = b"1\n" if name == marker[1] else b"0\n"
                if name != marker[1]:
                    (root / "captureunit.o").write_bytes(original)
                    subprocess.run([objcopy, "--rename-section",
                                    f"{marker[1]}={name}", "captureunit.o"],
                                   cwd=root, check=True)
                program = root / name
                subprocess.run([*driver, "-Fu", root, "-o", program, source],
                               cwd=root, check=True)
                # Count cycles due to the byte budget at the ordinary allocation pace.
                env = {**os.environ, "PASLANG_GCSTRESS": "0"}
                output = subprocess.check_output([*runner, program], cwd=root, env=env, timeout=30)
                if output != expected:
                    raise RuntimeError(f"{arch} {name} selected {output!r}, expected {expected!r}")
            print(f"ok {arch} current and mixed GC unit markers")


if __name__ == "__main__":
    main()
