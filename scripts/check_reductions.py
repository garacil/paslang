# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check integer reductions against Python integers and inspect both targets."""
import operator
import os
from pathlib import Path
import re
import subprocess
import sys


OPS = {'+': operator.add, 'xor': operator.xor, 'and': operator.and_, 'or': operator.or_}
TYPES = {'Byte': 8, 'Int8': 8, 'Word': 16, 'Int16': 16,
         'UInt32': 32, 'Int32': 32, 'Integer': 64}
SIZES = [*range(132), 253, 255, 256, 257, 1023, 1024, 1025, 2047, 2048, 2059]


def wrap(n, typ):
    bits = TYPES[typ]
    signed = typ.startswith('Int')
    offset = 1 << (bits - 1) if signed else 0
    return (n + offset) % (1 << bits) - offset


def cases():
    for t, typ in enumerate(TYPES):
        for k, op in enumerate(OPS):
            for down in (False, True):
                yield f'r{t}{k}{int(down)}', typ, op, down


def matrix():
    # Keep one procedure per shape so a correct scalar fallback alone
    # cannot satisfy the assembly checks.
    yield 'program foldtest;'
    for name, typ, op, down in cases():
        direction = 'b downto a' if down else 'a to b'
        yield f"""procedure {name}(a,b: Integer; seed: {typ});
var i: Integer; x: {typ};
begin
  i := 73;
  x := seed;
  for i := {direction} do x := x {op} data{typ}[i];
  WriteLn(x, ' ', i);
end;
procedure c{name}(a,b,seed: {typ});
var i,x: {typ};
begin
  i := 73;
  x := seed;
  for i := {direction} do x := x {op} i;
  WriteLn(x, ' ', i);
end;"""
    yield 'var j, n: Integer;'
    yield 'begin'
    for typ in TYPES:
        yield f'  for j := -9 to 2051 do data{typ}[j] := {typ}(j * 1718 xor (j shl 61));'
    for name, typ, op, down in cases():
        seed = wrap(0xa6c37449239732d6, typ)
        yield f'  for n := 0 to 131 do {name}(-7, n - 8, {seed});'
        for n in SIZES[132:]:
            yield f'  {name}(-7, {n - 8}, {seed});'
        # Leave exactly one element different from the identity. Move it
        # through all positions in a four-vector group and the remainder.
        if op in ('and', 'or'):
            identity = wrap(-1 if op == 'and' else 0, typ)
            yield f'  for j := -9 to 2051 do data{typ}[j] := {identity};'
            yield f"""  for j := -7 to 123 do
  begin
    data{typ}[j] := {seed};
    {name}(-7, 123, {identity});
    data{typ}[j] := {identity};
  end;
  for j := -9 to 2051 do data{typ}[j] := {typ}(j * 1718 xor (j shl 61));"""
        for a, b in intervals(typ):
            yield f'  c{name}({literal(a)}, {literal(b)}, {seed});'
    yield 'end.'


def literal(n):
    return 'Low(Integer)' if n == -(1 << 63) else str(n)


def intervals(typ):
    bits = TYPES[typ]
    low = -(1 << (bits - 1)) if typ.startswith('Int') else 0
    high = low + (1 << bits) - 1
    yield 11, 5
    for n in [0, 1, 2, 3, 4, 15, 31, 63, 119]:
        yield low, low + n
        yield high - n, high
        if low < 0:
            yield -n, n
    yield low, high
    yield low + 1, high
    yield low, high - 1


def expected():
    for name, typ, op, down in cases():
        seed = wrap(0xa6c37449239732d6, typ)
        combine = OPS[op]
        for n in SIZES:
            x = seed
            for i in range(-7, n - 7):
                x = combine(x, wrap(i * 1718 ^ (i << 61), typ))
            last = (-7 if down else n - 8) if n else 73
            yield name, f'{wrap(x, typ)} {last}'
        if op in ('and', 'or'):
            for _ in range(131):
                yield name, f'{seed} {-7 if down else 123}'
        for a, b in intervals(typ):
            x = seed
            if b - a < 1000:
                for i in range(a, b + 1):
                    x = combine(x, i)
            elif op == '+':
                x += (a + b) * (b - a + 1) // 2
            elif op == 'xor':
                # Entire domain cancels. At most one endpoint is missing.
                if a % 4:
                    x ^= a - 1
                if b % 4 != 3:
                    x ^= b + 1
            elif op == 'and':
                x = 0
            else:
                x = -1
            last = (a if down else b) if a <= b else 73
            yield 'c' + name, f'{wrap(x, typ)} {last}'


def routine(asm, name):
    found = re.search(rf'^p_f\.0_\d+_{name}:\n(.*?)^  \.cfi_endproc', asm, re.M | re.S)
    if not found:
        raise ValueError(f'missing {name}')
    return found[1]


def shape(path, arm, cpu):
    asm = path.read_text()
    wide = cpu == 'v3' or (cpu == 'native' and '%ymm' in routine(asm, 'r000'))
    for name, typ, op, down in cases():
        code = routine(asm, name)
        bits = TYPES[typ]
        if arm:
            ins = {'+': 'add', 'and': 'and', 'or': 'orr', 'xor': 'eor'}[op]
            lane = {8: '16b', 16: '8h', 32: '4s', 64: '2d'}[bits] if op == '+' else '16b'
            want = f'{ins} v3.{lane}, v3.{lane}, v7.{lane}'
        else:
            ins = 'padd' + {8: 'b', 16: 'w', 32: 'd', 64: 'q'}[bits] if op == '+' else 'p' + op
            want = f'v{ins} 96(%rsi), %ymm3, %ymm3' if wide else f'{ins} %xmm4, %xmm3'
            if ('vzeroupper' in code) != wide or ('%ymm' in code) != wide:
                raise ValueError(f'{path} {name} incorrect AVX2 selection')
        masked = wide and bits == 64 and not down and op != 'and'
        if code.count('vpmaskmovq ') != (4 if masked else 0):
            raise ValueError(f'{path} {name} unexpected masked tail')
        if want not in code:
            raise ValueError(f'{path} {name} missing {want}')
        counter = routine(asm, 'c' + name)
        if '.p2align 5' in counter:
            raise ValueError(f'{path} c{name} still loops')


def edge_cases(cmd, runner, binary, arm, cpu):
    source = Path('testdata/reductions.paslang')
    lines = source.read_text().splitlines()
    pos = lines.index('    x := x xor data[i];') + 1
    slice_pos = lines.index('  for i := 0 to last do x := x + data[i];') + 1
    env = dict(os.environ, PASLANG_MAXPROCS='1')
    for flags in ([[], ['-debug'], ['-checkptr']] if cpu == 'base' else [[]]):
        edge = binary.with_name(binary.name + '-edge' + ''.join(flags))
        subprocess.run([*cmd, '-inline', '0', *flags, '-o', edge, source], check=True)
        if subprocess.check_output([*runner, edge], env=env, timeout=60) != b'ok\n':
            raise ValueError(f'{edge} failed the alias, bound order or stack move checks')
        for arg, index, bounds, at in [('below', -8, '-7..2050', pos),
                                       ('above', 2051, '-7..2050', pos),
                                       ('slice', 2058, '0..2057', slice_pos)]:
            run = subprocess.run([*runner, edge, arg], capture_output=True, text=True,
                                 env=env, timeout=60)
            error = f'index {index} out of range [{bounds}] at line {at}'
            if run.returncode != 1 or error not in run.stderr:
                raise ValueError(f'{edge} expected {error}, got {run.stderr!r}')
        asm = edge.with_suffix('.s').read_text()
        packed = 'ext v1.16b' if arm else 'psrldq $8'
        guarded = routine(asm, 'pagesum')
        if ('vpmaskmovq ' in guarded) != ('%ymm' in guarded):
            raise ValueError(f'{edge} missing masked page boundary test')
        for name in ('readrange', 'pagesum', 'signedor', 'cooperative', 'aliassum'):
            code = routine(asm, name)
            if (packed in code) != (not flags and name != 'aliassum'):
                raise ValueError(f'{edge} unexpected reduction in {name}')
            if name == 'cooperative' and not flags and '1023' not in code:
                raise ValueError(f'{edge} lost its cooperative run limit')


def main():
    cc, native_units, arm_units, qemu, build = map(Path, sys.argv[1:])
    build.mkdir(parents=True, exist_ok=True)
    source = build / 'matrix.paslang'
    lines = list(matrix())
    arrays = [f'var data{t}: array[-9..2051] of {t};' for t in TYPES]
    source.write_text('\n'.join([lines[0], *arrays, *lines[1:]]) + '\n')
    want = list(expected())
    for target, cpu in [('amd64', 'base'), ('amd64', 'v3'), ('amd64', 'native'),
                        ('arm64', 'base'), ('arm64', 'max')]:
        arm = target == 'arm64'
        runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
        cmd = [cc, '-target', target, '-cpu', cpu, '-Fu', arm_units if arm else native_units]
        binary = build / f'{target}-{cpu}'
        subprocess.run([*cmd, '-inline', '0', '-o', binary, source], check=True)
        shape(binary.with_suffix('.s'), arm, cpu)
        if cpu == 'v3' and 'avx2' not in Path('/proc/cpuinfo').read_text():
            continue
        got = subprocess.check_output([*runner, binary], timeout=60, text=True).splitlines()
        if len(got) != len(want):
            raise ValueError(f'{binary} got {len(got)} lines, expected {len(want)}')
        for i, (actual, (name, value)) in enumerate(zip(got, want)):
            if actual != value:
                raise ValueError(f'{binary} {name} row {i} got {actual}, expected {value}')
        edge_cases(cmd, runner, binary, arm, cpu)
        print(f'ok reductions {target}/{cpu} ({len(got)} results and counters)', flush=True)


if __name__ == '__main__':
    main()
