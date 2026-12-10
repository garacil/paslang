# Copyright (C) 2026 Germán Luis Aracil Boned
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check descriptor lifetimes, actual buffer reuse and escape bailouts."""
import os
from pathlib import Path
import subprocess
import sys

compiler, build, arm_units, qemu = map(Path, sys.argv[1:])
fixture = Path("scripts/bench/readplace/lifetime/lifetime.paslang").read_text()


def replace(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f"expected exactly one occurrence of {old!r}")
    return source.replace(old, new)


def interval(source):
    source = replace(source, "sum, score: Integer;", "sum, score, start, warm, cycles: Integer;")
    source = replace(source, "  sum := 0;", """  sum := 0;
  GcCollect;
  cycles := HeapStat(0);
  start := HeapStat(7);
  warm := start;""")
    source = replace(source, "    for i := 0 to Width - 1 do\n    begin\n      n :=",
                     "    if batch = 2 then warm := HeapStat(7);\n"
                     "    for i := 0 to Width - 1 do\n    begin\n      n :=")
    return replace(source, "  Result := sum;", """  if HeapStat(0) <> cycles then Halt(20);
  WriteLn(HeapStat(7) - start, ' ', HeapStat(7) - warm);
  Result := sum;""")


def escaped(source):
    source = replace(source, "function Run", "var observed: ^Char;\n\nfunction Run")
    source = replace(source, "      retained[", """      if (batch = 0) and (i = 0) then observed := @rows[i][537];
      retained[""")
    return replace(source, "  Result := sum;", """  GcCollect;
  if observed^ <> 'A' then Halt(21);
  observed := nil;
  Result := sum;""")


def check_target(target, units, runner):
    out = build / f"exclusivecopy-{target}"
    out.mkdir(exist_ok=True, parents=True)
    env = dict(os.environ, PASLANG_MAXPROCS="1", PASLANG_GC="1000000",
               PASLANG_GCVERIFY="1", PASLANG_GCPOISON="1")

    def program(name, source):
        path = out / (name + ".paslang")
        path.write_text(source)
        exe = out / name
        subprocess.run([compiler.resolve(), "-target", target, "-cpu", "base", "-checkptr",
                        "-Fu", units.resolve(), "-o", exe, path], check=True)
        return exe

    def execute(exe, *args):
        return subprocess.check_output([*runner, exe, *args], env=env, text=True, timeout=90).splitlines()

    local = program("local", Path("testdata/exclusivecopy.paslang").read_text())
    if execute(local) != ["ok exclusivecopy"]:
        raise ValueError(f"{target}: local replacement")

    measured = program("measured", interval(fixture))
    pointer = program("pointer", escaped(fixture))
    for mode, checksum in (("ring", "4096 1389511872"), ("all", "4096 2069217152")):
        stats, result = execute(measured, mode)
        total, warm = map(int, stats.split())
        if result != checksum or execute(pointer, mode) != [checksum]:
            raise ValueError(f"{target} {mode}: retained or escaped value")
        if mode == "ring" and not (0 < total < 3_000_000 and warm == 0):
            raise ValueError(f"{target} ring: expected reuse after two batches, got {stats}")
        if mode == "all" and not (total >= 54_637_568 and warm >= 50_000_000):
            raise ValueError(f"{target} all: missing retained allocations, got {stats}")

    # The final row remains observable after the paired passes.
    outside = replace(fixture, "  Result := sum;", """  if rows[Width - 1][1] <> 'N' then Halt(22);
  Result := sum;""")
    last = program("last", outside)
    if execute(last, "ring") != ["4096 1389511872"]:
        raise ValueError(f"{target}: a row read after the outer loop")
    # Multiple rows may displace the same retained slot within one pass.
    collision = replace(fixture, "else SetLength(retained, Width);", "else SetLength(retained, Width div 2);")
    sizes = [4095, 4096, 8191, 8192, 16387, 65539, 17, 197]
    values = [(sizes[i % 8], 65 + i % 26) for i in range(4096)]
    total = 0
    for length, byte in values:
        total = (total * 31 + 257 * length + 25 * byte) & 0x7fffffff
    final = values[-32:]
    for i in range(4096):
        length, byte = final[i % 32]
        total = (total * 31 + length + byte) & 0x7fffffff
    if execute(program("collision", collision), "ring") != [f"4096 {total}"]:
        raise ValueError(f"{target}: repeated retained index")

    # A stable selector can confine ownership to one arm. Changing it
    # after a batch must preserve values still visible through other arms.
    guarded = replace(interval(fixture), "Run(KeepAll: Boolean)", "Run(KeepAll: Boolean; Mode: Integer)")
    guarded = replace(guarded, "Run(ParamStr(1) = 'all')", "Run(ParamStr(1) = 'all', 0)")
    guarded = replace(guarded, "      rows[i] := Copy(templates[current], 1, n);", """      case Mode of
        0: rows[i] := Copy(templates[current], 1, n);
        else rows[i] := templates[current];
      end;""")
    stable = program("stable", guarded)
    if execute(stable, "ring")[0].split()[1] != "0":
        raise ValueError(f"{target}: private case arm")
    mutable = replace(guarded, "    if batch = 2", "    Mode := batch mod 2;\n    if batch = 2")
    stats, result = execute(program("mutable", mutable), "ring")
    if result != "4096 1389511872" or int(stats.split()[1]) < 20_000_000:
        raise ValueError(f"{target}: changing ownership mode")
    # Inlining the index expression in the transfer must not rewrite the
    # fallback's separate copy of the expression to a stale temporary.
    stepped = replace(guarded, "function Run", """var visits: Integer;
function IndexAt(ix, limit: Integer): Integer;
begin
  visits := (visits * 11 + ix + 3) and $7fffffff;
  Result := ix mod limit;
end;

function Run""")
    stepped = replace(stepped, "retained[(batch * Width + i) mod", "retained[IndexAt(batch * Width + i, Batches * Width) mod")
    stepped = replace(stepped, "Run(ParamStr(1) = 'all', 0)", "Run(ParamStr(1) = 'all', Ord(ParamStr(2) = 'alias'))")
    stepped = replace(stepped, "  Result := sum;", "  WriteLn(visits);\n  Result := sum;")
    expected = 0
    for i in range(4096):
        expected = (expected * 11 + i + 3) & 0x7fffffff
    effect = program("effect", stepped)
    for mode in ("fresh", "alias"):
        if execute(effect, "ring", mode)[1:] != [str(expected), "4096 1389511872"]:
            raise ValueError(f"{target} {mode}: retained index evaluation")
    print(f"ok exclusivecopy {target}")


check_target("amd64", build, [])
check_target("arm64", arm_units, [qemu.resolve(), "-cpu", "cortex-a53"])
