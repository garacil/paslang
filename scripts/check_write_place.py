#!/usr/bin/env python3
"""Check the first token of each invalid destination before code generation."""
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

from pathlib import Path
import subprocess
import sys
import tempfile


HEADER = """program destination;
const Limit = 4;
      Text = 'abc';
type PInt = ^Integer;
     TValues = array of Integer;
     TRow = record X: Integer; S: string; end;
     TBox = class
       function Get: Integer;
       property Data: Integer read Get;
     end;
var i: Integer; p: PInt; b: TBox; r: TRow; s: string;
    slots: map[Integer] of PInt;
function TBox.Get: Integer; begin Result := 3; end;
function F(n: Integer): Integer; begin Result := n; end;
function G: Integer; begin Result := 5; end;
function Ptr: PInt; begin Result := p; end;
function WordOf: string; begin Result := 'test'; end;
function Row: TRow; begin Result.X := 1; end;
function Values: TValues; begin Result := nil; end;
begin
"""

CALL = 'cannot assign to the result of a call'
CONST = 'cannot assign to a constant'
EXPR = 'cannot assign to an expression'
FIELD = 'a field or an element of the value a call gives is no place to write'
CASES = [
    ('|F(1) := 2', CALL),
    ('|F(1) := MissingName', CALL),  # reject the destination before reading the RHS
    ('|G := 1', CALL),
    ('|b.Get() := 2', CALL),
    ('|Row() := r', CALL),
    ('|((F(1))) := 2', CALL),
    ('|(F(1) as Byte) += 1', CALL),
    ('|Limit := 2', CONST),
    ('|(Limit) += 2', CONST),
    ('|42 := 1', CONST),
    ("|'abc' := s", CONST),
    ("|Text[1] := 'x'", CONST),
    ('|(i + 1) := 2', EXPR),
    ('|i + 1 := 2', EXPR),
    ('|(@i) := p', EXPR),
    ('|(i + 1) xor= 3', EXPR),
    ('|Row().X += 1', FIELD),
    ('|(Row()).X := 1', FIELD),
    ("|WordOf()[1] := 'x'", FIELD),
    ('|b.Data := 3', 'cannot assign to a read-only property'),
    ('|b.Data += 4', 'cannot assign to a read-only property'),
    ('Inc(|Row().X)', FIELD),
    ('Inc(|F(1))', 'Inc needs a variable, got the result of a call'),
    ('Dec(|(i + 1))', 'Dec needs a variable, got an expression'),
    ('New(|Ptr())', 'New needs a variable, got the result of a call'),
    ('New(|i)', 'New requires a pointer, map, tree or heap variable'),
    ('SetLength(|i, 1)', 'SetLength needs a string or dynamic array variable'),
    ('SetLength(|Values(), 2)', 'SetLength needs a variable, got the result of a call'),
    ('SetLength(\n      |WordOf(), 1)', 'SetLength needs a variable, got the result of a call'),
    ('SetLength(|Row().S, 2)', FIELD),
    ('ReadLn(|WordOf())', 'ReadLn needs a variable, not a value'),
    ('NetRead(0, 1, |WordOf())', 'NetRead needs a variable, got the result of a call'),
    ('GetMem(|Ptr(), 8)', 'GetMem needs a variable, got the result of a call'),
    ('FillChar(|Limit, 1, 0)', 'FillChar needs a variable, got a constant'),
    ('Move(i, |F(1), 1)', 'Move needs a variable, got the result of a call'),
    ('Move(|F(1), i, 1)', 'Move needs an addressable operand'),
    ('i := CompareByte(i, |1, 1)', 'CompareByte needs an addressable operand'),
    ('i := IndexByte(|F(1), 1, 0)', 'IndexByte needs an addressable operand'),
    ('p := @|1', '@ needs an addressable operand'),
]
for op in '+ - * / div mod shl shr sar rol ror and or xor nand nor xnor andnot'.split():
    CASES.append((f'|F(1) {op}= 1', CALL))


def check(compiler, units, target, runner, work):
    flags = [compiler, '-Fu', units, '-target', target, '-cpu', 'base']
    for statement, reason in CASES:
        left, right = (HEADER + '  ' + statement + ';\nend.\n').split('|')
        line = left.count('\n') + 1
        col = len(left.rsplit('\n', 1)[-1]) + 1
        (work / 'bad.paslang').write_text(left + right)
        expected = f'paslangc: {reason} at {line}:{col} in bad.paslang\n'
        result = subprocess.run([*flags, '-o', work / 'bad', 'bad.paslang'], cwd=work,
                                capture_output=True, timeout=30, text=True)
        assert result.returncode == 1 and not result.stdout and result.stderr == expected, (
            target, statement, expected, result)
        assert not any(p.name != 'bad.paslang' for p in work.iterdir()), statement

    # A pointer stored in a table needs the slot address for New.
    (work / 'slot.paslang').write_text(HEADER + """
  New(slots);
  New(slots[1]);
  slots[1]^ := 42;
  WriteLn(slots[1]^);
end.
""")
    source = Path('testdata/writeplace.paslang').resolve()
    for path, output in [(work / 'slot.paslang', b'42\n'), (source, source.with_suffix('.out').read_bytes())]:
        exe = work / path.stem
        subprocess.run([*flags, '-o', exe, path], cwd=work, check=True, timeout=60)
        assert subprocess.check_output([*runner, exe], cwd=work, timeout=30) == output
    print('ok write destinations', target, len(CASES), 'diagnostics and two valid programs')


if __name__ == '__main__':
    compiler, units, target, *runner = sys.argv[1:]
    if runner:
        runner[0] = Path(runner[0]).resolve()
    units = Path(units).resolve()
    with tempfile.TemporaryDirectory(dir=units, prefix='write-place-') as tmp:
        check(Path(compiler).resolve(), units, target, runner, Path(tmp))
