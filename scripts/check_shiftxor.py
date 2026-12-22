# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare loop-carried shifts, XORs and byte folds with a serial unsigned model."""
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

function Chain(x, n: Integer): Integer;
var i: Integer;
begin
  for i := 1 to n do
  begin
    x := x xor (x shl STEP);
    x := x xor (x shr STEP);
  end;
  Result := x;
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
  for n := 0 to 17 do WriteLn(Chain(-1 - n, n));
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
    for n in range(18):
        x = MASK - n
        for _ in range(n):
            x ^= (x << step) & MASK
            x ^= x >> step
        yield x - (1 << 64) if x >= (1 << 63) else x


TEXT = "0Xxy" * 521
BYTES = """program bytes;
const Text = 'LITERAL';
type TData = array[-7..2073] of Byte; TSlice = array of Byte;
var data: TData; s: TSlice; n, j: Integer;

function LiteralFold(n, h: Integer): Integer;
var i: Integer;
begin
  for i := 1 to n do h := (h xor Ord(Text[i])) * 1099511628211;
  Result := h;
end;

function Plus(const a: TData; first, last, h: Integer): Integer;
var i: Integer;
begin
  for i := first to last do h := (h + Integer(a[i])) * 257;
  Result := h;
end;

function Minus(input: TSlice; h: Integer): Integer;
var i: Integer; a: TSlice;
begin
  a := input;
  for i := 0 to High(a) do h := (h - a[i]) * (-11);
  Result := h;
end;

function ViaParameter(a: TSlice; h: Integer): Integer;
var i: Integer;
begin
  for i := 0 to High(a) do h := (h - a[i]) * (-11);
  Result := h;
end;

function Vary(const a: TData; h: Integer): Integer;
var i: Integer;
begin
  for i := -7 to 2073 do h := (h xor a[i]) * i;
  Result := h;
end;

procedure Test(count: Integer);
begin
  WriteLn(LiteralFold(count, -19));
  WriteLn(Plus(data, -7, count - 8, 77));
  SetLength(s, count);
  for j := 0 to High(s) do s[j] := data[j - 7];
  WriteLn(Minus(s, -33));
  WriteLn(ViaParameter(s, -33));
end;

begin
  for j := -7 to 2073 do data[j] := Byte(j * 179);
  if ParamCount = 1 then WriteLn(Plus(data, -7, 2074, 0));
  if ParamCount = 2 then WriteLn(Plus(data, -8, 99, 0));
  for n := 0 to 65 do Test(n);
  for n := 1023 to 1025 do Test(n);
  Test(2081);
  WriteLn(Vary(data, 7));
end.
"""


def byte_results():
    def signed(x):
        return x - (1 << 64) if x >= 1 << 63 else x

    data = [(j * 179) & 255 for j in range(-7, 2074)]
    for count in (*range(66), 1023, 1024, 1025, len(data)):
        x, y, z = -19, 77, -33
        for i in range(count):
            x = ((x ^ ord(TEXT[i])) * 1099511628211) & MASK
            y = ((y + data[i]) * 257) & MASK
            z = ((z - data[i]) * -11) & MASK
        yield from map(signed, (x, y, z, z))
    x = 7
    for j, b in enumerate(data, -7):
        x = ((x ^ b) * j) & MASK
    yield signed(x)


def check_bytes(image, runner, env, a64):
    actual = subprocess.check_output([*runner, image], env=env, timeout=30, text=True)
    if list(map(int, actual.splitlines())) != list(byte_results()):
        raise ValueError(f'{image}: incorrect byte fold')
    for count, index in [(1, 2074), (2, -8)]:
        bad = subprocess.run([*runner, image, *(['bounds'] * count)],
                             capture_output=True, env=env, timeout=30, text=True)
        if bad.returncode != 1 or f'index {index} out of range [-7..2073] at line 16' not in bad.stderr:
            raise ValueError(f'{image}: incorrect byte fold bounds failure {bad.stderr}')
    asm = image.with_suffix('.s').read_text()
    grouped = 'ldrb w3, [x9, #7]' if a64 else 'movzbl 31(%rsi), %edx'
    for name in ('literalfold', 'plus', 'minus', 'vary'):
        label = f'p_f.0_{len(name)}_{name}:'
        body = asm.split(label, 1)[1].split('.cfi_endproc', 1)[0]
        if (grouped in body) != (name != 'vary'):
            raise ValueError(f'{image}: wrong byte fold selection for {name}')


def repeated(folder, compiler, native, arm, qemu, env):
    # Different starts, odd and even multipliers, full and partial groups,
    # low-byte cycles, and a loop that must still fault on its first byte.
    text = ''.join(chr(65 + (j * 17 + j // 9) % 26) for j in range(1111))
    program = [f"program folds; const Data = '{text}';"]
    calls, expected, selected = [], [], []
    cases = [(1, 32, 257, 1), (2, 33, 261, -11), (4, 97, 259, 257),
             (8, 1024, 260, 16777619), (16, 1025, 263, 1099511628211),
             (32, len(text), 519, 3), (3, 73, 7, 17), (1, 31, 20, 7),
             (7, 81, 19, 22), (1, 98, 17, 0), (1, 111, 21, 31)]
    for j, (first, last, count, factor) in enumerate(cases):
        name = f'case{j}'
        bound = 'Length(Data)' if last == len(text) else str(last)
        arg = 'var h' if j == len(cases) - 1 else 'h'
        program.append(f"""procedure {name}({arg}: Integer);
var i, pass: Integer;
begin
  for pass := 3 to {count + 2} do
    for i := {first} to {bound} do
      h := (h xor Ord(Data[i])) * ({factor});
  WriteLn(h, ' ', i, ' ', pass);
end;""")
        calls.append(f'h := -999; {name}(h);')
        value = -999
        for _ in range(count):
            for byte in text[first - 1:last].encode():
                value = ((value ^ byte) * factor) & MASK
        if value >> 63:
            value -= 1 << 64
        expected.append(f'{value} {last} {count + 2}')
        selected.append((name, j < 6))
    program.append("""procedure Fault;
var i, pass, h: Integer;
begin
  h := 3;
  for pass := 1 to 21 do
    for i := 0 to 70 do
      h := (h xor Ord(Data[i])) * 13;
  WriteLn(h);
end;
var h: Integer;
begin
  if ParamCount > 0 then Fault;""")
    program.extend(calls + ['end.'])
    source = folder / 'folds.paslang'
    source.write_text('\n'.join(program) + '\n')
    for target, cpu in [('amd64', 'base'), ('amd64', 'native'),
                        ('arm64', 'base'), ('arm64', 'max')]:
        a64 = target == 'arm64'
        runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if a64 else []
        image = folder / f'{target}-{cpu}-passes'
        subprocess.run([compiler, '-target', target, '-cpu', cpu, '-inline', '0',
                        '-Fu', arm if a64 else native, '-o', image, source], check=True)
        actual = subprocess.check_output([*runner, image], env=env, timeout=30, text=True)
        if actual.splitlines() != expected:
            raise ValueError(f'{image}: incorrect repeated fold or final counter\n{actual}')
        bad = subprocess.run([*runner, image, 'bounds'], env=env, timeout=30,
                             capture_output=True, text=True)
        if bad.returncode != 1 or 'index 0 out of range' not in bad.stderr:
            raise ValueError(f'{image}: incorrect repeated fold failure {bad.stderr}')
        asm = image.with_suffix('.s').read_text()
        for name, enabled in selected + [('fault', False)]:
            label = f'p_f.0_{len(name)}_{name}:'
            body = asm.split(label, 1)[1].split('.cfi_endproc', 1)[0]
            if ('p_f.6_passtr14_repeatbytefold' in body) != enabled:
                raise ValueError(f'{image}: wrong repeated fold selection for {name}')
    print('ok repeated byte folds, counters and checked fallback on amd64 and arm64')


def check(compiler, native, arm, qemu):
    folder = native / 'shiftxor-tests'
    folder.mkdir(exist_ok=True)
    env = dict(os.environ, PASLANG_MAXPROCS='1')
    repeated(folder, compiler, native, arm, qemu, env)
    for step in (1, 2, 3, 4, 5, 63, 'bytes'):
        source = folder / f'fold{step}.paslang'
        if step == 'bytes':
            source.write_text(BYTES.replace('LITERAL', TEXT))
        else:
            source.write_text(SOURCE.replace('STEP', str(step)))
            want = list(expected(step))
        for target, cpu in [('amd64', 'base'), ('amd64', 'native'),
                            ('arm64', 'base'), ('arm64', 'max')]:
            a64 = target == 'arm64'
            runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if a64 else []
            image = folder / f'{target}-{cpu}-{step}'
            subprocess.run([compiler, '-target', target, '-cpu', cpu, '-inline', '0',
                            '-Fu', arm if a64 else native, '-o', image, source], check=True)
            if step == 'bytes':
                check_bytes(image, runner, env, a64)
                continue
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
            if a64:
                chain = re.search(r'^p_f\.0_5_chain:\n(.*?)^\s*\.cfi_endproc', asm, re.M | re.S)[1]
                for shift in ('lsl', 'lsr'):
                    if not re.search(rf'eor (x\d+), \1, \1, {shift} #{step}$', chain, re.M):
                        raise ValueError(f'{image}: separate {shift} and xor')
            if grouped != (step <= 4):
                raise ValueError(f'{image}: wrong grouped loop selection')
        case = 'ordered byte folds' if step == 'bytes' else f'logical shift by {step} and xor'
        print(f'ok {case} on amd64 and arm64')


if __name__ == '__main__':
    check(*(Path(arg).resolve() for arg in sys.argv[1:]))
