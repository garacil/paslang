# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the index proofs in the linked amd64 loops of P558."""
import re
import subprocess
import sys


def instructions(path, name):
    symbol = f'p_f.0_{len(name)}_{name}'
    text = subprocess.check_output(
        ['objdump', '--no-show-raw-insn', f'--disassemble={symbol}', path], text=True)
    for line in text.splitlines():
        m = re.match(r'^\s*([0-9a-f]+):\s+(\w+)\s*(.*)', line)
        if m and not m[2].startswith(('nop', 'data16', 'cs', 'xchg')):
            yield int(m[1], 16), m[2], m[3]


def loops(code):
    index = {}
    for i, (pc, op, args) in enumerate(code):
        index[pc] = i
        if op.startswith('j') and op != 'jmp':
            start = index.get(int(args.split()[0], 16))
            if start is not None:
                yield code[start:i + 1]


def check(path, profile):
    for name in ('sum', 'prefix', 'copy2', 'sumb'):
        code = list(instructions(path, name))
        wide = any('%ymm' in args for _, _, args in code)
        if name == 'sum' and (profile == 'v3' or wide):
            # AVX2 replaces the short remainder loop with masked loads.
            # Check the whole 32-word loop, including its only branch.
            body = ['vpaddq'] * 8 + ['add', 'dec', 'jne']
            if profile == 'base' or not any(
                    [op for _, op, _ in loop] == body and
                    all('(' in args and '%ymm' in args for _, _, args in loop[:8]) and
                    loop[8][2].startswith('$0x100,') for loop in loops(code)):
                raise ValueError(f'{path} missing the 11-instruction AVX2 sum loop')
            if sum(op == 'vpmaskmovq' for _, op, _ in code) != 4:
                raise ValueError(f'{path} missing the masked sum remainder')
        elif not any(len(loop) <= 5 for loop in loops(code)):
            raise ValueError(f'{path} no loop of at most five instructions in {name}')


if __name__ == '__main__':
    native, base, v3 = sys.argv[1:]
    check(native, 'native')
    check(base, 'base')
    check(v3, 'v3')
