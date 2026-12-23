#!/usr/bin/env python3
# This file is part of paslang's tests.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later. See COPYING.

"""Check ownership, growth and initialization in counted loops."""

import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


BINDINGS = """program bindings;
var total: Integer;
function Step: Integer;
begin
  total := 37;
  Result := 5;
end;

function Checked(value: Integer): Integer;
begin
  asm amd64 (value: in rsi; Result: out rax)
    movq %rsi, %rax
  end;
  asm arm64 (value: in x1; Result: out x0)
    mov x0, x1
  end;
  if Result = -4 then Exit(7);
end;

procedure Exchange(var a, b: Integer);
begin
  asm amd64 (a: in rsi; b: in rdi; a: out rax; b: out rcx)
    movq %rdi, %rax
    movq %rsi, %rcx
  end;
  asm arm64 (a: in x2; b: in x3; a: out x0; b: out x1)
    mov x0, x3
    mov x1, x2
  end;
end;

procedure Count(var location: Integer);
begin
  Dec(location, Checked(-4));
end;

var x, y: Integer;
begin
  Inc(total, Step);
  if total <> 42 then Halt(1);
  Count(total);
  if (total <> 35) or (Checked(19) <> 19) then Halt(2);
  x := 4;
  y := 9;
  Exchange(x, y);
  if (x <> 9) or (y <> 4) then Halt(3);
  WriteLn('ok');
end.
"""


PERIODIC = """program periodic;
var
  text, alias: string;
  i, j, n, factor: Integer;
begin
  for n := 1023 to 1027 do
  begin
    text := StringOfChar('x', n);
    alias := text;
    for i := 3 to Length(text) do text[i] := Char((i * 34) and 255);
    if i <> n then Halt(1);
    for j := 1 to n do
    begin
      if alias[j] <> 'x' then Halt(2);
      if j < 3 then
      begin
        if text[j] <> 'x' then Halt(3);
      end
      else if Ord(text[j]) <> ((j * 34) mod 256) then Halt(4);
    end;
  end;
  SetLength(text, 131077);
  for i := 1 to Length(text) do text[i] := Char((i * 29) and 255);
  if i <> Length(text) then Halt(5);
  for j := 1 to Length(text) do
    if Ord(text[j]) <> ((j * 29) mod 256) then Halt(6);
  factor := Length(text) - 131070;
  for i := 1 to Length(text) do text[i] := Char((i * factor) and 255);
  for j := 1 to Length(text) do
    if Ord(text[j]) <> ((j * 7) mod 256) then Halt(7);
  WriteLn('ok');
end.
"""


PAIRED = """program paired;
var i, hits, total, bound: Integer;
procedure Tick;
begin
  Inc(hits);
  if hits = 2 then GcCollect;
end;
procedure AddValue(n: Integer);
begin
  total := total + n;
end;
begin
  bound := 9;
  for i := 0 to bound do Tick;
  if (hits <> 10) or (i <> 9) then Halt(1);
  for i := 5 downto -3 do Tick;
  if (hits <> 19) or (i <> -3) then Halt(2);
  for i := High(Integer)-3 to High(Integer) do Tick;
  if (hits <> 23) or (i <> High(Integer)) then Halt(3);
  for i := Low(Integer)+2 downto Low(Integer) do Tick;
  if (hits <> 26) or (i <> Low(Integer)) then Halt(4);
  for i := 20 to bound do Tick;
  if hits <> 26 then Halt(5);
  for i := 1 to 1 do Tick;
  if hits <> 27 then Halt(6);
  for i := 1 to bound do AddValue(i);
  if total <> 45 then Halt(7);
  WriteLn('ok');
end.
"""


APPEND = """program words;
var
  a, other: array of Integer;
  i, j: Integer;
begin
  for i := -9 to 250012 do
    a := Append(a, i * 17);
  if (i <> 250012) or (Length(a) <> 250022) then Halt(1);
  for j := 0 to High(a) do
    if a[j] <> (j - 9) * 17 then Halt(2);
  other := a;
  SetLength(other, Length(other) + 1);
  if other[250022] <> 0 then Halt(3);
  a := Append(a, 0);
  other := Append(other, 99);
  for i := 1 to 21 do
    a := Append(a, i);
  if (other[250023] <> 99) or (a[250023] <> 1) then Halt(4);
  other := a;
  SetLength(other, 2);
  a := other;
  for i := 1 to 3 do
    a := Append(a, i);
  if (a[2] <> 1) or (a[4] <> 3) then Halt(5);
  WriteLn('ok');
end.
"""

ESCAPE = """program escaping;
var a: array of Integer; i: Integer;
function Next: Integer;
begin
  Result := Length(a) + 10;
end;
begin
  for i := 1 to 25 do
    a := Append(a, i);
  for i := 1 to 25 do
    a := Append(a, Next());
  if (Length(a) <> 50) or (a[49] <> 59) then Halt(1);
  WriteLn('ok');
end.
"""

PREFIX = """program strings;
uses paslib;
var
  i, total: Integer;
  a, b, saved: string;
begin
  total := 0;
  for i := -11 to 105 do
  begin
    a := 'id-' + IntToStr(i);
    total := total + Length(a);
  end;
  if total <> TOTAL then Halt(1);
  for i := 10 to 19 do
  begin
    b := 'id-' + IntToStr(i);
    if i = 12 then saved := b;
  end;
  if (saved <> 'id-12') or (b <> 'id-19') then Halt(2);
  if not TryRewritePrefixedInt('ok-', 42, saved) then Halt(3);
  if (saved <> 'ok-42') or (b <> 'id-19') then Halt(4);
  b := saved;
  if not TryRewritePrefixedInt('p-', -91, b) then Halt(5);
  if (saved <> 'ok-42') or (b <> 'p--91') then Halt(6);
  if TryRewritePrefixedInt('p-', 1, b) then Halt(7);
  if b <> 'p--91' then Halt(8);
  WriteLn('ok');
end.
""".replace('TOTAL', str(sum(len(f'id-{i}') for i in range(-11, 106))))

MAPS = """program tables;
uses paslib;
var
  m: map[Integer] of Integer;
  t: map[string] of Integer;
  keys: array of string;
  i: Integer;
begin
  New(m);
  for i := 1 to 3501 do m[i * 19] := i;
  for i := 1 to 3501 do if m[i * 19] <> i then Halt(1);
  for i := 1 to 1000 do Delete(m, i * 19);
  for i := 1 to 3501 do m[i * 19] := -i;
  if Length(m) <> 3501 then Halt(2);
  for i := 1 to 3501 do if m[i * 19] <> -i then Halt(3);
  New(m);
  for i := 1 to 3031 do m[i mod 4] := i;
  if (Length(m) <> 4) or (m[3] <> 3031) then Halt(4);
  SetLength(keys, 1031);
  for i := 0 to 1030 do keys[i] := 'k' + IntToStr(i * 5);
  New(t);
  for i := 0 to 1030 do t[keys[i]] := i;
  keys[99][1] := 'x';
  if (t['k495'] <> 99) or (Length(t) <> 1031) then Halt(5);
  WriteLn('ok');
end.
"""


BYTES = """program substitute;
type TBuf = array of Byte;
var
  a: TBuf;
  table: array[0..255] of Byte;
  count: array[0..255] of Integer;
  i, n, j: Integer;
procedure Apply(buf: TBuf; last: Integer);
var i: Integer;
begin
  for i := 3 to last do buf[i] := table[buf[i]];
  for i := 3 to last do count[buf[i]] := count[buf[i]] + 1;
end;
begin
  SetLength(a, 1050);
  for i := 0 to 255 do table[i] := Byte(i * 3 + 255);
  for n := 0 to 1044 do
  begin
    for i := 0 to 1049 do a[i] := Byte(i div 9);
    Apply(a, n);
    for j := 0 to 1049 do
      if (j >= 3) and (j <= n) then
      begin
        if a[j] <> Byte((j div 9) * 3 + 255) then Halt(1);
        count[a[j]] := count[a[j]] - 1;
      end
      else if a[j] <> Byte(j div 9) then Halt(2);
    for j := 0 to 255 do if count[j] <> 0 then Halt(3);
  end;
  WriteLn('ok');
end.
"""

OFFSET = """program offset;
var
  a: array of Byte;
  table: array[0..255] of Byte;
  count: array[0..255] of Integer;
  i: Integer;
begin
  SetLength(a, 35);
  for i := 0 to 255 do table[i] := Byte(i + 1);
  for i := 0 to 33 do a[i + 1] := table[a[i]];
  for i := 0 to 33 do count[a[i]] := count[a[i + 1]] + 1;
  for i := 0 to 33 do if (a[i] <> i) or (count[i] <> 1) then Halt(1);
  WriteLn('ok');
end.
"""

HUGE = """program oversized;
var m: map[Integer] of Integer;
begin
  New(m, High(Integer));
  m[1] := 2;
  if (Length(m) <> 1) or (m[1] <> 2) then Halt(1);
  WriteLn('ok');
end.
"""


def generators():
    """Compare every byte and the final signed seed with a modular oracle."""
    procedures, calls, output = [], [], []
    for num, (factor, bias, shift) in enumerate([
            (1664525, 1013904223, 1), (1664525, 31, 24),
            (-214013, 2531011, 16), (1664525, 31, 25)]):
        procedures.append(f"""procedure Fill{num}(buf: TBuf; last: Integer);
var x, i: Integer;
begin
  x := -97;
  for i := 2 to last do
  begin
    x := x * {factor} + {bias};
    buf[i] := Byte(x shr {shift});
  end;
  finalSeed := x;
end;
""")
        for size in [0, 1, 7, 8, 9, 15, 16, 1023, 1024, 1025]:
            calls.append(f"""  Fill{num}(a, {size + 1});
  WriteLn(finalSeed);
  for j := 2 to {size + 1} do WriteLn(a[j]);""")
            x, values = -97, []
            for _ in range(size):
                x = (x * factor + bias) & ((1 << 64) - 1)
                values.append((x >> shift) & 255)
            output.append(x if x < 1 << 63 else x - (1 << 64))
            output.extend(values)
    source = """program generate;
type TBuf = array of Byte;
var a: TBuf; j, finalSeed: Integer;
""" + ''.join(procedures) + """begin
  SetLength(a, 1027);
""" + '\n'.join(calls) + """
end.
"""
    return source, ''.join(f'{x}\n' for x in output).encode()


def run(argv, cwd, env=None):
    p = subprocess.run(argv, cwd=cwd, env=env, capture_output=True, timeout=120)
    assert p.returncode == 0 and not p.stderr, (argv, p.returncode, p.stderr)
    return p.stdout


def main():
    compiler, build, qemu = map(lambda arg: Path(arg).resolve(), sys.argv[1:])
    stress = dict(os.environ, PASLANG_GCVERIFY='1', PASLANG_GCSTRESS='1',
                  PASLANG_GCPOISON='1', PASLANG_MAXPROCS='1')
    program_fill, expected = generators()
    with tempfile.TemporaryDirectory(dir=build) as temp:
        work = Path(temp)
        for target, cpu in [('amd64', 'base'), ('amd64', 'native'),
                            ('arm64', 'base'), ('arm64', 'max')]:
            arm = target == 'arm64'
            units = build / 'a64' if arm else build
            launcher = [qemu, '-cpu', 'max' if cpu == 'max' else 'cortex-a53'] if arm else []
            for name, program in [('bindings', BINDINGS), ('periodic', PERIODIC), ('paired', PAIRED),
                                  ('words', APPEND), ('escaping', ESCAPE),
                                  ('strings', PREFIX), ('tables', MAPS),
                                  ('oversized', HUGE), ('substitute', BYTES),
                                  ('offset', OFFSET), ('generate', program_fill)]:
                source = work / (name + '.paslang')
                source.write_text(program)
                exe = work / name
                opts = ['-inline', '0'] if name in ('bindings', 'paired', 'substitute', 'generate') else []
                run([compiler, *opts, '-target', target, '-cpu', cpu, '-Fu', units,
                     '-o', exe, source], work)
                code = exe.with_suffix('.s').read_text()
                if name == 'bindings' and not arm:
                    body = code.split('p_f.0_7_checked:\n', 1)[1].split('.cfi_endproc', 1)[0]
                    assert 'pushq %rax' not in body and 'popq %rsi' not in body, body
                    assert 'cmpq $-4, %rax' in body, body
                    assert 'addq %rax, v_total(%rip)' in code, 'step spilled'
                if name == 'periodic':
                    setup = 'mov x2, #1024' if arm else 'movl $1024, %ecx'
                    copy = 'bl rt_memcpy' if arm else 'call rt_memcpy'
                    assert code.count(setup + '\n  ' + copy) == 2, (target, cpu, 'period')
                if name == 'paired':
                    call = '  bl ' if arm else '  call '
                    assert code.count(call + 'p_f.0_4_tick') == 12, (target, cpu, 'pair')
                    assert code.count(call + 'p_f.0_8_addvalue') == 1, (target, cpu, 'argument')
                if name in ('words', 'escaping'):
                    assert ('_pasheapgrowwords' in code) == (name == 'words'), (name, target)
                if name in ('substitute', 'offset'):
                    grouped = 'ldrb w2, [x9, #7]' if arm else 'movzbl 7(%rsi), %eax'
                    assert code.count(grouped) == (2 if name == 'substitute' else 0), (
                        target, cpu, name, code.count(grouped))
                if name == 'strings':
                    # Three explicit calls and one private assignment.
                    assert len(re.findall(r'(?:bl|call) .*_tryrewriteprefixedint$', code, re.M)) == 4
                if name == 'tables':
                    calls = re.findall(r'((?:[^\n]*\n){4})  (?:call|bl) .*_pasmapnew$', code, re.M)
                    assert len(calls) == 3, calls
                    for block, count in zip(calls, (3501, 0, 1031)):
                        if count:
                            assert str(count) in block, block
                        else:
                            assert '3031' not in block, block
                if name == 'generate':
                    bodies = re.findall(r'^p_f\.0_5_fill[0-3]:\n(.*?)^\s*\.cfi_endproc',
                                        code, re.M | re.S)
                    assert len(bodies) == 4
                    if arm:
                        assert [body.count(', x4, x5') for body in bodies] == [8, 8, 8, 0]
                    else:
                        assert ['imulq %rdi,' in body for body in bodies] == [True] * 3 + [False]
                        if cpu == 'base':
                            assert 'vpackusdw' not in code
                want = expected if name == 'generate' else b'ok\n'
                for env in (None, stress):
                    assert run([*launcher, exe], work, env) == want, (target, cpu, name)
            print('ok counted growth', target, cpu, flush=True)


if __name__ == '__main__':
    main()
