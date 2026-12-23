# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare raw vector results with scalar libm and explicit rounding points."""
import ctypes
import math
import os
from pathlib import Path
import random
import re
import struct
import subprocess
import sys
import tempfile

libm = ctypes.CDLL('libm.so.6')
for fn, ty in ((libm.fmaf, ctypes.c_float), (libm.fma, ctypes.c_double)):
    fn.argtypes = [ty, ty, ty]
    fn.restype = ty


def single(x):
    return ctypes.c_float(x).value


def add(x, y):
    return single(x + y)


def total(x):
    if len(x) == 8:
        x = list(map(add, x[:4], x[4:]))
    return add(add(x[0], x[1]), add(x[2], x[3]))


def inputs():
    # The product rounds to one before cancellation on an unfused target.
    for fmt, n, power, limit in [('f', 8, 23, 127), ('d', 4, 52, 1023)]:
        u = 2.0 ** -power
        large = 2.0 ** limit
        tiny = 2.0 ** (1 - limit - power)
        for values in ((1+u, 1-u, -1), (large, 2, -large), (-0., 1, -0.),
                       (tiny, .5, tiny), (math.inf, 0, 1), (1, math.nan, 2)):
            yield b''.join(struct.pack('<'+fmt, v)*n for v in values)
    for a in ((1e20, 1, -1e20, 2, 0, 0, 0, 0), (1e20, 1, 2, 3, -1e20, 4, 5, 6),
              (-0.,)*8, (1, 1, 1, 1, 2, 3, 5, 7)):
        yield struct.pack('<8f', *a) + bytes(64)
    rng = random.Random(809)
    for _ in range(512):
        yield rng.getrandbits(768).to_bytes(96, 'little')


def model(block, fused):
    x, y, z = (struct.unpack_from('<8f', block, i) for i in (0, 32, 64))
    p, q, r = (struct.unpack_from('<4d', block, i) for i in (0, 32, 64))
    f32 = libm.fmaf if fused else lambda a, b, c: add(single(a*b), c)
    f64 = libm.fma if fused else lambda a, b, c: a*b + c
    v = list(map(f32, x, y, z))
    t = list(map(f64, p, q, r))
    chain = add(add(add(total(x[:4]), total(x)), total(y[:4])), total(y))
    return (('f', v + v[:4]), ('d', t + t[:2]),
            ('f', [total(x), total(x[:4]), total(v)] + v + v),
            ('d', t), ('f', v + list(map(f32, x, y, v)) + [chain]))


def compare(raw, blocks, fused):
    offset = 0
    for i, block in enumerate(blocks):
        for fmt, values in model(block, fused):
            for value in values:
                want = struct.pack('<'+fmt, value)
                got = raw[offset:offset+len(want)]
                if want != got and not (math.isnan(value) and math.isnan(struct.unpack('<'+fmt, got)[0])):
                    raise ValueError((i, offset, fmt, got.hex(), want.hex()))
                offset += len(want)
    if offset != len(raw):
        raise ValueError((offset, len(raw)))


def tile_hash(depth, rounds, fused):
    """The benchmark's 4 x 16 tile, accumulated one Single at a time."""
    mac = libm.fmaf if fused else lambda x, w, a: add(single(x*w), a)
    checksum = 0
    for r in range(rounds):
        v = [0.] * 64
        for i in range(r & 15, (r & 15) + depth):
            x = [single(((i*13 + j*47) % 251 - 125) / 127) for j in range(16)]
            for c in range(4):
                w = single(((i*31 + c*53) % 239 - 119) / 113)
                for j, value in enumerate(x):
                    k = c*16 + j
                    v[k] = mac(value, w, v[k])
        for bits in struct.unpack('<64I', struct.pack('<64f', *v)):
            checksum = (31*checksum + bits) & 0x7fffffff
    return checksum


def check_tile(compiler, cpu, runner, folder, env, fused):
    source = Path('scripts/bench/convblock/tile.paslang').resolve()
    subprocess.run([*compiler, 'conv', '-cpu', cpu, source], cwd=folder, env=env,
                   check=True, timeout=90)
    if cpu == 'zen1':
        asm = (folder/'build/conv.s').read_text()
        body = asm.split('\np_f.0_6_kernel:\n', 1)[1].split('.cfi_endproc', 1)[0]
        dest = re.findall(r'vfmadd231ps .*?, .*?, (%ymm[0-9]+)', body)
        # One scalar trip and eight copies of the body. Require the
        # original two loads, four broadcasts and eight FMAs in each.
        if len(dest) != 72 or len(set(dest)) != 8 or 'call ' in body or '%rbp' in body:
            raise ValueError(('expected a reduction in registers', dest))
        ops = re.findall(r' (vmovdqu|vbroadcastss|vfmadd231ps) ', body)
        step = ['vmovdqu'] * 2 + ['vbroadcastss', 'vfmadd231ps', 'vfmadd231ps'] * 4
        if ops != step * 9 + ['vmovdqu'] * 8 or dest != dest[:8] * 9:
            raise ValueError(('unexpected vector traffic in the tile', ops, dest))
        before = asm.split('  call p_f.0_6_kernel', 1)[0].splitlines()[-17:]
        if any('pushq' in line for line in before) or not any('jae ' in line for line in before):
            raise ValueError(('expected register arguments and a checked output', before))
    for depth, rounds in [(1, 1), (7, 17), (8, 4), (9, 6), (15, 2),
                          (16, 3), (17, 7), (576, 2)]:
        out = subprocess.check_output([*runner, './conv', str(depth), str(rounds)],
                                      cwd=folder, env=dict(env, PASLANG_MAXPROCS='1'), timeout=90)
        got = int(out.split()[0])
        expected = tile_hash(depth, rounds, fused)
        if got != expected:
            raise ValueError(('tile', cpu, depth, rounds, got, expected))

    source = Path('testdata/convwide.paslang').resolve()
    subprocess.run([*compiler, 'wide', '-cpu', cpu, source], cwd=folder, env=env,
                   check=True, timeout=90)
    if cpu == 'zen1':
        asm = (folder/'build/wide.s').read_text()
        body = asm.split('\np_f.0_4_wide:\n', 1)[1].split('.cfi_endproc', 1)[0]
        dest = re.findall(r'vfmadd231ps .*?, .*?, (%ymm[0-9]+)', body)
        inner = body[body.index('vbroadcastss '):body.rindex('vfmadd231ps ') + 40]
        if (len(set(dest)) != 12 or inner.count('vbroadcastss ') != 3 or
                inner.count('vmovdqu ') != 4 or '(%rbp)' in inner):
            raise ValueError(('expected 12 live accumulators and four weight loads', dest))
    subprocess.run([*runner, './wide'], cwd=folder, check=True, timeout=90,
                   env=dict(env, PASLANG_MAXPROCS='1'))


def check_empty(compiler, cpu, runner, folder, env):
    # A value defined only inside the loop is zero at exit on zero
    # trips. A mask spanning the array bound needs a checked call.
    src = folder / 'empty.paslang'
    src.write_text("""program empty;
type PV = ^V256;
var data: array[0..9] of V256; result: V256; i: Integer;
procedure Dot(x, y, dst: PV; n: Integer);
var acc, u, v: V256; j: Integer;
begin
  acc := VSplatF32(0);
  for j := 0 to n - 1 do
  begin
    u := x[0];
    v := y[0];
    acc := VFmaF32(u, v, acc);
    Inc(x);
    Inc(y);
  end;
  dst[0] := acc;
end;
procedure Last(x, y, dst: PV; n: Integer);
var acc, u, v: V256; j: Integer;
begin
  acc := VSplatF32(0);
  for j := 0 to n - 1 do
  begin
    u := x[0];
    v := y[0];
    acc := VFmaF32(u, v, acc);
    Inc(x);
    Inc(y);
  end;
  dst[0] := u;
end;
begin
  for i := 0 to 9 do data[i] := VSplatF32(2);
  Dot(nil, nil, @result, -1);
  if VSumF32(result) <> 0 then Halt(1);
  Dot(nil, nil, @result, 0);
  if VSumF32(result) <> 0 then Halt(2);
  Dot(@data[0], @data[1], @result, 9);
  if VSumF32(result) <> 288 then Halt(3);
  Last(@data[0], @data[1], @result, 9);
  if VSumF32(result) <> 16 then Halt(4);
  Last(nil, nil, @result, 0);
  if VSumF32(result) <> 0 then Halt(5);
  for i := 1 to 4 + ParamCount do
    Dot(@data[2 * (i and 7)], @data[i and 7], @result, 1);
end.
""")
    subprocess.run([*compiler, 'empty', '-inline', '0', '-cpu', cpu, src],
                   cwd=folder, env=env, check=True, timeout=90)
    if cpu == 'zen1':
        asm = (folder/'build/empty.s').read_text()
        for name, count in [('3_dot', 9), ('4_last', 1)]:
            proc = asm.split('\np_f.0_' + name + ':\n', 1)[1].split('.cfi_endproc', 1)[0]
            if proc.count('vfmadd231ps ') != count:
                raise ValueError(('unexpected FMA count', name, proc))
    subprocess.run([*runner, './empty'], cwd=folder, env=env, check=True, timeout=90)
    failure = subprocess.run([*runner, './empty', 'bounds'], cwd=folder, env=env,
                             capture_output=True, timeout=90)
    if failure.returncode != 1 or b'index 10 out of range [0..9]' not in failure.stderr:
        raise ValueError(('missing array bounds diagnostic', failure))



def check(compiler, units, target, qemu=None):
    arm = target == 'arm64'
    env = dict(os.environ, LC_ALL='C', PASLANG_GCVERIFY='1')
    env.pop('PASLANG_CPU', None)
    blocks = list(inputs())
    source = Path('testdata/vfma.paslang').resolve()
    with tempfile.TemporaryDirectory(dir=units) as tmp:
        folder = Path(tmp).resolve()
        (folder/'input').write_bytes(b''.join(blocks))
        cmd = [Path(compiler).resolve(), '-Fu', Path(units).resolve(), '-target', target, '-o', 'probe']
        flags = set()
        if not arm:
            flags = set(Path('/proc/cpuinfo').read_text().split('flags', 1)[1].splitlines()[0].split())
        requirements = {'avx2': {'avx2'}, 'fma': {'fma'},
                        'zen1': set('pni ssse3 sse4_1 sse4_2 popcnt cx16 avx avx2 bmi1 bmi2 fma '
                                    'f16c movbe abm aes pclmulqdq rdrand sha_ni rdseed adx'.split())}
        profiles = ('base', 'max') if arm else ('base', 'avx2', 'fma', 'zen1', 'native')
        for cpu in profiles:
            subprocess.run([*cmd, '-cpu', cpu, source], cwd=folder, env=env, check=True, timeout=90)
            asm = (folder/'build/probe.s').read_text()
            tile = asm.split('\np_f.0_4_tile:\n', 1)[1].split('.cfi_endproc', 1)[0]
            fused = arm or cpu in ('fma', 'zen1')
            if cpu == 'native':
                fused = 'fma' in flags
            if arm:
                if not all(word in asm for word in ('fmla ', '.2d, ', 'faddp s', 'faddp v')):
                    raise ValueError('missing NEON operation')
                if len(re.findall(r'fmla .*\.s\[0\]', tile)) < 12:
                    raise ValueError('scalar weight not shared by both halves')
            else:
                for width in ('ps', 'pd'):
                    if bool(re.search(r'vfmadd\d+'+width, asm)) != fused:
                        raise ValueError((cpu, width))
                    if not fused and not all(op+width+' ' in asm for op in ('mul', 'add')):
                        raise ValueError(('missing fallback', cpu, width))
                if cpu == 'zen1' and (tile.count('vfmadd231ps ') < 6 or tile.count('vbroadcastss ') < 6):
                    raise ValueError('spilled accumulators or missing broadcasts')
                if cpu in ('base', 'fma') and '%ymm' in tile:
                    raise ValueError('wide register on a split target')
                if not requirements.get(cpu, set()).issubset(flags):
                    print('compile only vfma', target, cpu)
                    continue
            runner = [Path(qemu).resolve(), '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
            check_empty(cmd[:-1], cpu, runner, folder, env)
            check_tile(cmd[:-1], cpu, runner, folder, env, fused)
            for procs in ('1', '4'):
                dest = folder/f'output-{cpu}-{procs}'
                subprocess.run([*runner, './probe', 'input', dest], cwd=folder, check=True, timeout=90,
                               env=dict(env, PASLANG_MAXPROCS=procs))
                compare(dest.read_bytes(), blocks, fused)
            if cpu == 'base':
                subprocess.run([*cmd, '-cpu', cpu, '-checkptr', source], cwd=folder,
                               env=env, check=True, timeout=90)
                subprocess.run([*runner, './probe', 'input', 'checked'], cwd=folder, check=True,
                               timeout=90, env=dict(env, PASLANG_MAXPROCS='2'))
                compare((folder/'checked').read_bytes(), blocks, fused)
            print('ok vfma', target, cpu, len(blocks), 'vectors, 1 and 4 processors')
        for expr, reason in [('VFmaF32(x,x)', 'takes 3'), ('VFmaF64(x,y,x)', 'one width'),
                             ('VFmaF32(1,x,x)', 'takes a V128'), ('VSumF32(1)', 'takes a V128'),
                             ('VSumF32(x,y)', 'takes 1')]:
            dest = 's' if expr.startswith('VSum') else 'x'
            (folder/'bad.paslang').write_text('program bad; var x: V128; y: V256; s: Single; '
                                              f'begin {dest} := {expr}; end.\n')
            r = subprocess.run([*cmd, 'bad.paslang'], cwd=folder, env=env, capture_output=True, timeout=60)
            if r.returncode != 1 or reason not in r.stderr.decode():
                raise ValueError((expr, r))


if __name__ == '__main__':
    check(*sys.argv[1:])
