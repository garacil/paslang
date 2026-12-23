# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""P862. Compare guarded, disjoint runs against the whole-integer model."""
import os
from pathlib import Path
import runpy
import struct
import subprocess
import sys
import tempfile


def cases():
    # Match the KindC codes of PasRotMem. Bit 8 carries the incoming bit.
    for n in (1, 7, 8, 15, 16, 31, 32, 39, 40, 63, 64, 71, 72, 79, 127,
              128, 135, 136, 143, 144, 145, *range(256, 288)):
        for kind in (*range(1, 13), 20, 21):
            for i, count in enumerate((-3, 0, *range(1, 9), 65, 8*n - 1, 8*n + 1)):
                yield n, (n + i) % 4, kind, count
    for n in (65535, 65536, 65537, 65551, 65552, 65553, 131111):
        for kind in (*range(1, 13), 20, 21):
            for i, count in enumerate((-7, 3, 8*n - 5, 524289)):
                yield n, i, kind, count
    # Streaming threshold, full lines and an incomplete final run.
    for n in (2097151, 2097152, 2097153, 2101265):
        for side, kind, count in ((0, 11, 0), (1, 12, 3), (2, 11, -7), (3, 20, 513)):
            yield n, side, kind, count

    # The streaming loop holds one 128-byte block across iterations.
    # End the run on either side of a block boundary, with matching
    # source and destination offsets and a one-byte carry window.
    for n in (2097152, 2097152 + 4096, 2097152 + 4215, 2097152 + 4233):
        for side in (0, 3):
            yield n, side, 11, 3


def write_model(path):
    model = runpy.run_path('scripts/rotmodel.py')
    names = dict(zip((11, 12, *range(1, 11)), model['WORDS'], strict=True))
    # The source pattern repeats after 32768 bytes.
    a, b = [bytes((i * 73 + (i >> 7) + seed) & 255 for i in range(32768)) * 68
            for seed in (29, 168)]
    with path.open('wb') as stream:
        for index, (n, side, kind, k) in enumerate(cases()):
            off = len(a) - n if side & 1 else 0
            x = int.from_bytes(a[off:off+n], 'little')
            carry = index & 1
            if kind in (20, 21):
                y = int.from_bytes(b[off:off+n], 'little')
                value = model['funnel'](kind == 20, n * 8, x, y, k)
                bit = carry
            else:
                value, bit = model['rot'](names[kind], n * 8, x, carry, k)
            stream.write(struct.pack('<5q', n, side, kind + 256 * carry, k, bit))
            stream.write(value.to_bytes(n, 'little'))
    return index + 1


def check(compiler, units, target, qemu=None):
    arm = target == 'arm64'
    env = dict(os.environ, PASLANG_MAXPROCS='1', PASLANG_ASYNCPREEMPTOFF='1')
    with tempfile.TemporaryDirectory(dir=units) as tmp:
        folder = Path(tmp).resolve()
        total = write_model(folder / 'model')
        source = Path('testdata/rotbounds.paslang').resolve()
        for cpu in ('base', 'max' if arm else 'native'):
            runner = [Path(qemu).resolve(), '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
            subprocess.run([Path(compiler).resolve(), '-Fu', Path(units).resolve(),
                            '-target', target, '-cpu', cpu, '-o', 'probe', source],
                           cwd=folder, check=True, env=env, timeout=90)
            if not arm:
                asm = (folder / 'build/probe.s').read_text()
                loop = asm.split('\nrt_rotwords:\n', 1)[1].split('\n.popsection', 1)[0]
                if not all(s in loop for s in ('psrlq ', 'psllq ', 'movntdq ', 'sfence', 'shrdq ')):
                    raise RuntimeError('missing rotation path')
                bulk = loop.split('.rot_store:', 1)[1].split('jae .rot_stream', 1)[0]
                first = bulk.index('movntdq ')
                if '128(%rsi,%rdx)' not in bulk[:first] or '136(%rsi,%rdx)' not in bulk[:first]:
                    raise RuntimeError('rotation must read the next block before streaming')
                if cpu == 'base' and '%ymm' in loop:
                    raise RuntimeError('AVX2 on the base processor')
            r = subprocess.run([*runner, './probe', 'model'], cwd=folder, env=env,
                               capture_output=True, timeout=120)
            if r.returncode or r.stderr or r.stdout != f'{total}\n'.encode():
                raise RuntimeError((target, cpu, r))
            print('ok rotbounds', target, cpu, total)


if __name__ == '__main__':
    check(*sys.argv[1:])
