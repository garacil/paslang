# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check guarded string walks against an independent scalar traversal."""
from pathlib import Path
import re
import subprocess
import sys


def indexed(tokens, active):
    total = 17
    last = -7
    for last, token in enumerate(tokens):
        if not token:
            active = 0
        elif token.startswith('!'):
            total += 7
        elif active:
            total += 4
        else:
            active = 1
    return total * 10000 + last * 10 + active


def cursor(tokens):
    if not tokens:
        return 0
    active = True
    total = 0
    for token in tokens:
        if not token:
            active = False
        elif token.startswith('!'):
            total += 3
        else:
            total += 8 * active
            active = True
    return total * 100000 + (len(tokens) - 1) * 10 + len(tokens[-1])


def expected():
    words = [''] * 5 + ['!tag'] * 4 + ['\0', '!'] + ['abc'] * 6
    for n in range(71):
        tokens = [words[(i * 13 + n * 7) % 17] for i in range(n)]
        count = sum(x.startswith('!') for x in tokens)
        yield f'{n} {indexed(tokens, 0)} {indexed(tokens, 2)} {cursor(tokens)} {count}'
    yield '1 xtag !tag'
    yield '?tag !tag'
    yield '!tag #tag'


def check_shape(assembly, arm, fast):
    for name in ('indexed', 'cursor', 'prefixes', 'keep', 'edit', 'capture'):
        match = re.search(rf'^p_f\.0_\d+_{name}:\n(.*?)^  \.cfi_endproc', assembly, re.M | re.S)
        if not match:
            raise ValueError(f'missing function {name}')
        code = match[1]
        grouped = fast and name in ('indexed', 'cursor', 'prefixes')
        # A full group reads eight descriptors. The three tails cover 4+2+1.
        loads = code.count('ldp x0, x4, [x2, #') if arm else code.count('cmpb $33, (%rax)')
        if loads != (15 if grouped else 0):
            raise ValueError(f'{name} has {loads} grouped reads, fast={fast}')
        if grouped:
            body = code.split('  cmp x1, #8' if arm else '  cmpq $8, %rcx')
            if len(body) != 3 or 'rt_boundsfail' in body[1] or '.shm' in body[1]:
                raise ValueError(f'{name} kept a bounds check or a sharing mark inside the group')


def main():
    cc, native_units, arm_units, qemu, build = map(Path, sys.argv[1:])
    build.mkdir(parents=True, exist_ok=True)
    want = list(expected())
    for arch, cpu in [('amd64', 'base'), ('amd64', 'native'), ('arm64', 'base'), ('arm64', 'max')]:
        arm = arch == 'arm64'
        runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
        cmd = [cc, '-target', arch, '-cpu', cpu, '-Fu', arm_units if arm else native_units]
        for mode, flags in [('ordinary', []), ('separate', ['-inline', '0']),
                            ('checked', ['-checkptr']), ('debug', ['-debug'])]:
            binary = build / f'{arch}-{cpu}-{mode}'
            subprocess.run([*cmd, *flags, '-o', binary, 'scripts/fixtures/stringwalk.paslang'],
                           check=True)
            got = subprocess.check_output([*runner, binary], timeout=60, text=True).splitlines()
            for actual, expected_line in zip(got, want, strict=True):
                if actual != expected_line:
                    raise ValueError(f'{binary} gave {actual}, expected {expected_line}')
            if mode != 'ordinary':
                check_shape(binary.with_suffix('.s').read_text(), arm, mode == 'separate')
        print(f'ok guarded string walks {arch}/{cpu}', flush=True)


if __name__ == '__main__':
    main()
