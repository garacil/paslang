# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check scratch storage without observing any unwritten byte."""
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


def run(cmd, root, procs=1, error=None):
    env = dict(os.environ, LC_ALL='C', PASLANG_MAXPROCS=str(procs))
    proc = subprocess.run(cmd, capture_output=True, cwd=root, env=env, timeout=90)
    if error is not None:
        if proc.returncode != 1 or error not in proc.stderr.decode():
            raise RuntimeError((cmd, error, proc))
    elif proc.returncode or proc.stderr:
        raise RuntimeError((cmd, proc))
    return proc.stdout


def reject():
    fixed = 'array[0..1] of Integer'
    need = 'noinit requires one fixed-size local array without pointers'
    local = 'procedure P; var a: '
    tail = ' {$noinit}; begin end; begin P; end.'
    for typ in ('Integer', 'array of Integer', 'array[1..3] of Pointer',
                'array[0..0] of array[0..1] of string',
                'array[1..2] of record f: array[0..1] of ^Integer; end',
                'array[0..1] of array of Byte', 'array[1..2] of Callback',
                'array[0..1] of Meta', 'array[1..2] of chan of Integer'):
        yield local + typ + tail, need
    yield local + 'array[0..0] of ' * 34 + 'Pointer' + tail, need
    prefix = local + fixed
    yield 'var a: ' + fixed + ' {$noinit}; begin end.', need
    yield 'procedure P; var a,b: ' + fixed + tail, need
    yield 'safe ' + prefix + tail, 'noinit is forbidden in safe code'
    yield prefix + ' {$noinit on}; begin end; begin end.', 'noinit takes no arguments'
    yield prefix + ' {$noinit', 'unterminated noinit'
    for extra in (' = (0,0)', ' absolute buf', ' {$noinit}'):
        yield prefix + ' {$noinit}' + extra + '; begin end; begin end.', 'noinit must end'
    escape = 'noinit array a may escape its routine'
    yield 'var p1: Pointer; ' + prefix + ' {$noinit}; begin p1 := @a; end; begin P; end.', escape
    yield ('function P: Pointer; var a: ' + fixed +
           ' {$noinit}; begin Result := @a[1]; end; begin end.'), escape
    yield ('function P: Callback; var a: ' + fixed + ' {$noinit}; begin '
           'Result := procedure begin a[0] := 1; end; end; begin end.'), escape


def errors(root, cc):
    header = ('program bad; type Callback = procedure; C = class end; Meta = class of C;\n')
    for body, msg in reject():
        (root / 'bad.paslang').write_text(header + body + '\n')
        run([*cc, '-o', 'bad', 'bad.paslang'], root, error=msg)


def maps(asm):
    # Compare every call's actual descriptor, including the live string
    # between the two arrays. Label numbers can change with the prologue.
    desc = dict(re.findall(r'^(\.Lgd\d+):\n  \.quad (.+)$', asm, re.M))
    refs = re.findall(r'^  \.quad \.Lgm\d+, (\.Lgd\d+)$', asm, re.M)
    if not refs or not desc:
        raise RuntimeError('missing call maps')
    return [desc[key] for key in refs]


def boundaries(root, cc, runner):
    # Reuse and dirty each frame. Check each byte on the next entry.
    # An overrun at the high end could corrupt the argument or saved BP.
    procedures, calls = [], []
    for n in [248, *range(256, 520, 8), 32768, 262144, 262152]:
        procedures.append(f"""procedure Probe{n}(x: Integer);
var bytes: array[1..{n}] of Byte;
begin
  for i := 1 to {n} do
  begin
    if bytes[i] <> 0 then Halt(11);
    bytes[i] := 77;
  end;
  if x <> 42 then Halt(12);
end;""")
        calls.append(f'Probe{n}(42); Probe{n}(42);')
    text = ['program zero; var i: Integer;', *procedures, 'begin', *calls, 'end.']
    (root / 'zero.paslang').write_text('\n'.join(text))
    run([*cc, '-inline', '0', '-o', 'zero', 'zero.paslang'], root)
    run([*runner, root / 'zero'], root)


def check(compiler, units, target, qemu=None):
    text = Path('testdata/noinit.paslang').read_text()
    plain = re.sub(r'\{\$noinit\}', '', text, flags=re.I)
    for cpu in ('base', 'max' if qemu else 'native'):
        with tempfile.TemporaryDirectory(dir=units) as tmp:
            root = Path(tmp).resolve()
            cc = [Path(compiler).resolve(), '-Fu', Path(units).resolve(),
                  '-target', target, '-cpu', cpu, '-tune', 'generic']
            runner = [Path(qemu).resolve(), '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if qemu else []
            if cpu == 'base':
                errors(root, cc)
            boundaries(root, cc, runner)
            for flags in (['-inline', '0'], ['-inline', '1000'], ['-debug']):
                tables = []
                for name, body in [('regular', plain), ('scratch', text)]:
                    src = root / 'probe.paslang'
                    src.write_text(body)
                    run([*cc, *flags, '-o', name, src], root)
                    asm = (root / 'build' / (name + '.s')).read_text()
                    tables.append(maps(asm))
                    borrow = asm.split('_6_borrow:\n', 1)[1].split('.cfi_endproc', 1)[0]
                    wide = not qemu and '.mcp_medium:' in asm
                    clear = 'stp xzr, xzr' if qemu else 'vmovdqa %ymm0,' if wide else 'rep stosq'
                    ends = asm.split('_8_readends:\n', 1)[1].split('.cfi_endproc', 1)[0]
                    if not qemu and 'call rt_memcpy' not in ends:
                        raise RuntimeError(('missing copy', flags, ends))
                    if not qemu and ('vzeroupper' in ends.split('call rt_memcpy')[1]) != wide:
                        raise RuntimeError(('upper lanes', flags, ends))
                    if (clear in borrow) != (name == 'regular') or 'rt_morestack' not in borrow:
                        raise RuntimeError((target, cpu, flags, name, borrow))
                    for ps in (1, 4):
                        if run([*runner, root / name], root, ps) != b'4\n':
                            raise RuntimeError((name, ps, flags))
                if tables[0] != tables[1]:
                    raise RuntimeError((target, cpu, flags, 'changed pointer maps'))
            print('ok noinit', target, cpu, 'frame, pointer maps and diagnostics')


if __name__ == '__main__':
    check(*sys.argv[1:])
