# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare grouped logical shifts and XOR with a serial unsigned model."""
import os
from pathlib import Path
import re
import subprocess
import sys

MASK = (1 << 64) - 1
SOURCE = """program shiftxor;
type TData = array[-7..2073] of Integer; TSlice = array of Integer;
var data: TData; s: TSlice; n, j: Integer;

function Fold(const a: TData; first, last, seed: Integer): Integer;
var i: Integer;
begin
  for i := first to last do seed := (seed shr STEP) xor a[i];
  Result := seed;
end;

function FoldSlice(a: TSlice; seed: Integer): Integer;
var i: Integer;
begin
  for i := 0 to High(a) do seed := (seed shr STEP) xor a[i];
  Result := seed;
end;

procedure Shared(var a: TData; var v: Integer);
var i: Integer;
begin
  for i := 0 to 63 do v := (v shr STEP) xor a[i];
end;

function Back(const a: TData; n: Integer): Integer;
var i: Integer;
begin
  for i := 63 downto 0 do n := (n shr STEP) xor a[i];
  Result := n;
end;

procedure Changing(var a: TData);
var i, limit: Integer;
begin
  limit := 63;
  for i := 0 to limit do
  begin
    limit := (limit shr STEP) xor a[i];
  end;
  WriteLn(limit);
end;

begin
  for j := -7 to 2073 do data[j] := (j * 179) xor ((j + 7) shl 61);
  if ParamCount <> 0 then
    WriteLn(Fold(data, -7, 2074, 0));
  for n := 0 to 81 do WriteLn(Fold(data, -7, n - 8, -123));
  for n := 1015 to 1031 do WriteLn(Fold(data, 3, n + 2, -1));
  WriteLn(Fold(data, -7, 2073, 5));
  WriteLn(FoldSlice(s, -17));
  SetLength(s, 2059);
  for j := 0 to High(s) do s[j] := data[j - 7];
  WriteLn(FoldSlice(s, -17));
  WriteLn(Back(data, -17));
  Changing(data);
  Shared(data, data[41]);
  WriteLn(data[41]);
end.
"""


def expected(step):
    data = {i: (i * 179 ^ ((i + 7) << 61)) & MASK for i in range(-7, 2074)}

    def fold(indices, seed, alias=False):
        for i in indices:
            seed = ((seed & MASK) >> step) ^ data[i]
            if alias:
                data[41] = seed
        return seed - (1 << 64) if seed >= (1 << 63) else seed

    for n in range(82):
        yield fold(range(-7, n - 7), -123)
    for n in range(1015, 1032):
        yield fold(range(3, 3 + n), -1)
    yield fold(range(-7, 2074), 5)
    yield -17
    yield fold(range(-7, 2052), -17)
    yield fold(range(63, -1, -1), -17)
    yield fold(range(64), 63)
    yield fold(range(64), data[41], True)


def check(compiler, native, arm, qemu):
    folder = native / 'shiftxor-tests'
    folder.mkdir(exist_ok=True)
    env = dict(os.environ, PASLANG_MAXPROCS='1')
    for step in (1, 2, 3, 4, 5, 63):
        source = folder / f'fold{step}.paslang'
        source.write_text(SOURCE.replace('STEP', str(step)))
        want = list(expected(step))
        for target, cpu in [('amd64', 'base'), ('amd64', 'native'),
                            ('arm64', 'base'), ('arm64', 'max')]:
            a64 = target == 'arm64'
            runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if a64 else []
            image = folder / f'{target}-{cpu}-{step}'
            subprocess.run([compiler, '-target', target, '-cpu', cpu, '-inline', '0',
                            '-Fu', arm if a64 else native, '-o', image, source], check=True)
            actual = subprocess.check_output([*runner, image], env=env, timeout=30, text=True)
            if list(map(int, actual.splitlines())) != want:
                raise ValueError(f'{image}: incorrect shift, tail, seed, bound or alias')
            bad = subprocess.run([*runner, image, 'bounds'], capture_output=True,
                                 env=env, timeout=30, text=True)
            if bad.returncode != 1 or 'index 2074 out of range [-7..2073] at line 8' not in bad.stderr:
                raise ValueError(f'{image}: incorrect bounds failure {bad.stderr}')
            asm = image.with_suffix('.s').read_text()
            fold = re.search(r'^p_f\.0_4_fold:\n(.*?)^\s*\.cfi_endproc', asm, re.M | re.S)[1]
            grouped = ('ldp x3, x4' in fold if a64 else
                       'vpsrlvq' in fold or 'xorq 24(%rsi), %rax' in fold)
            if grouped != (step <= 4):
                raise ValueError(f'{image}: wrong grouped loop selection')
        print(f'ok logical shift by {step} and xor on amd64 and arm64')


if __name__ == '__main__':
    check(*(Path(arg).resolve() for arg in sys.argv[1:]))
