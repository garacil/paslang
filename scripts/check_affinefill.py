# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check every filled word, guard and tail, plus grouped code on both targets."""
import os
import re
import subprocess
import sys
from pathlib import Path


SOURCE = Path('testdata/affinefill.paslang').resolve()
BOTTOM, TOP, MASK = -5, 2059, 0x7fffffff


def expected():
    def words(seed, indexes, mask):
        for i in indexes:
            seed = (seed * 33 + i + 17) & mask
            yield seed

    yield -87
    seed = -(1 << 63)
    for i in range(-3, 64):
        seed = (seed * 65539 + i + 257) & 0x1ffff
        yield seed
    yield -87
    yield seed

    yield from words(7, range(4), MASK)
    seed = (1 << 63) - 1
    for i in range(-2, 2):
        seed = (seed * 65539 + i + 257) & 0x1ffff
        yield seed
    last = list(words(-1, range(4), MASK))[-1]
    yield last
    yield from words(13, range(3), MASK)
    yield last
    idx = range(17)
    ordinary = list(words(12, idx, MASK))
    aliased = ordinary.copy()
    aliased[5] = ordinary[-1]
    yield from aliased
    yield from words(12, idx, 0x7575)
    for value in words(-123, idx, 0xff):
        yield value - 256 if value >= 128 else value
    for value in words(-3, idx, 2**64 - 17):
        yield value - 2**64 if value >= 2**63 else value
    yield from [12, *ordinary[:-1]]
    checked = [-87] * len(idx)
    seed = 9223372036854775
    for i in idx:
        if seed * 33 >= 2**63:
            yield f'overflow {i} {seed}'
            break
        seed = checked[i] = seed * 33 + i + 17
    yield from checked
    yield from words(37, range(BOTTOM, BOTTOM + 64), MASK)
    yield from words(-(1 << 63), range(4), MASK)


def check_leaf(assembly, arm, vector):
    for name in ('shortfill', 'shiftedfill'):
        code = re.search(rf'^p_f\.0_\d+_{name}:\n(.*?)^\s*\.cfi_endproc', assembly, re.M | re.S)[1]
        if re.search(r'^  (?:call|bl?|j\w+|b\.\w+) ', code, re.M):
            raise ValueError(f'{name}: expected a straight-line leaf')
        if arm:
            if 'mla v2.4s' not in code or code.count('stp q0, q1, [x0]') != 1:
                raise ValueError(f'{name}: missing four widened NEON results')
        elif vector:
            if 'vpmulld' not in code or code.count('vmovdqu %ymm0, (%rdi)') != 1:
                raise ValueError(f'{name}: missing 32-byte AVX2 store')
        elif len(re.findall(r'movq %rax, (?:0|8|16|24)\(%rdi\)', code)) != 4:
            raise ValueError(f'{name}: missing four scalar stores')


def check_shape(assembly, arm):
    # Count stores in one straight-line backedge, excluding the scalar
    # bounds-failure path and stack traffic outside the loop.
    branch = r'^  (?:b(?:\.\w+)?|j\w+) (\.L\d+)$'
    store = r'^  str x\d+, \[x(?!29\b)\d+' if arm else r'^  movq %\w+, [^\n]*\(%(?!rbp|rsp)\w+'
    for name in ('fill', 'cooperative', 'asyncfill'):
        code = re.search(rf'^p_f\.0_\d+_{name}:\n(.*?)^\s*\.cfi_endproc', assembly, re.M | re.S)[1]
        metadata = re.search(rf'^\.section pasasync\.p_f\.0_\d+_{name},', assembly, re.M)
        if bool(metadata) != (name != 'cooperative'):
            raise ValueError(f'{name}: incorrect preemption mode')
        if ('1023' in code) != (name == 'cooperative'):
            raise ValueError(f'{name}: incorrect limit on the counted run between guard checks')
        labels = {m[1]: m.end() for m in re.finditer(r'^(\.L\d+):$', code, re.M)}
        for jump in re.finditer(branch, code, re.M):
            start = labels.get(jump[1], jump.end())
            if start >= jump.start():
                continue
            loop = code[start:jump.start()]
            if not re.search(branch, loop, re.M) and len(re.findall(store, loop, re.M)) >= 4:
                break
        else:
            raise ValueError(f'{name}: missing four grouped stores in a single loop iteration')


def main():
    compiler, native_units, arm_units, qemu, build = (Path(arg).resolve() for arg in sys.argv[1:])
    build.mkdir(parents=True, exist_ok=True)
    want = [str(x) for x in expected()]
    store_line = SOURCE.read_text().splitlines().index('    data[i] := seed;') + 1
    partial_line = SOURCE.read_text().split('procedure Partial(')[0].count('\n') + 1
    partial_line = SOURCE.read_text().splitlines().index('    data[i] := seed;', partial_line) + 1
    env = dict(os.environ, PASLANG_MAXPROCS='1')
    # Check AVX2 selection even when the host only executes the base ISA.
    v3 = build / 'amd64-v3'
    subprocess.run([compiler, '-target', 'amd64', '-cpu', 'v3', '-inline', '0',
                    '-Fu', native_units, '-o', v3, SOURCE], check=True)
    asm = v3.with_suffix('.s').read_text()
    check_leaf(asm, False, True)
    for name in ('fill', 'other', 'asyncfill', 'cooperative', 'aliased', 'holes',
                 'keepseed', 'partial', 'narrow', 'unsignedfill', 'beforeupdate', 'checked'):
        code = re.search(rf'^p_f\.0_\d+_{name}:\n(.*?)^\s*\.cfi_endproc', asm, re.M | re.S)[1]
        grouped = name in ('fill', 'other', 'asyncfill', 'cooperative')
        if ('vpmulld' in code) != grouped:
            raise ValueError(f'{name}: wrong AVX2 affine fill selection')
        if grouped and len(re.findall(r'vmovdqu %ymm\d+,', code)) < 4:
            raise ValueError(f'{name}: missing full group of vector stores')
    for target, cpu in [('amd64', 'base'), ('amd64', 'native'), ('arm64', 'base'), ('arm64', 'max')]:
        arm = target == 'arm64'
        runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
        for mode in (['ordinary', 'checkptr', 'debug'] if cpu == 'base' else ['ordinary']):
            binary = build / f'{target}-{cpu}-{mode}'
            command = [compiler, '-target', target, '-cpu', cpu, '-inline', '0',
                       '-Fu', arm_units if arm else native_units]
            if mode != 'ordinary':
                command.append('-' + mode)
            subprocess.run([*command, '-o', binary, SOURCE], check=True)
            if cpu == 'base' and 'vpmulld' in binary.with_suffix('.s').read_text():
                raise ValueError(f'{binary}: unexpected packed multiply on base')
            run = [*runner, binary]
            output = subprocess.check_output(run, text=True, timeout=60, env=env).splitlines()
            if output != want:
                raise ValueError(f'{binary}: output differs from signed, unsigned or alias oracle')
            for arg, index in [('below', BOTTOM - 1), ('above', TOP + 1)]:
                result = subprocess.run([*run, arg], capture_output=True, text=True, timeout=60, env=env)
                error = f'index {index} out of range [{BOTTOM}..{TOP}] at line {store_line}'
                if result.returncode != 1 or error not in result.stderr:
                    raise ValueError(f'{binary} {arg}: expected {error}, got {result.stderr}')
            result = subprocess.run([*run, 'partial'], capture_output=True, text=True, timeout=60, env=env)
            if result.returncode != 1 or f'index 4 out of range [0..3] at line {partial_line}' not in result.stderr:
                raise ValueError(f'{binary}: lost dynamic bounds check, got {result.stderr}')
            if mode == 'ordinary':
                assembly = binary.with_suffix('.s').read_text()
                check_leaf(assembly, arm, 'vpmulld' in assembly)
                check_shape(assembly, arm)
            print(f'ok affine fills {target}/{cpu}/{mode}', flush=True)


if __name__ == '__main__':
    main()
