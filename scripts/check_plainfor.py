# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check counted loops, global counters, index proofs and cooperative polls."""
from pathlib import Path
import re
import subprocess
import sys


def routine(assembly, name):
    label = 'pas_main' if name == 'main' else rf'p_f\.0_\d+_{name}'
    found = re.search(rf'^{label}:\n(.*?)^  \.cfi_endproc', assembly, re.M | re.S)
    if not found:
        raise ValueError(f'missing routine {name}')
    return found[1]


def direct(code, name, arm, condition):
    # The first branch can skip an empty loop. Only the conditional
    # jump at the bottom should go back, to the aligned loop head.
    if re.search(r'(?:[#$]|lea[q]? -?)1023\b', code):
        raise ValueError(f'{name} computes a run end')
    labels = re.findall(r'^  \.p2align 5\n(\.L\d+):', code, re.M)
    if len(labels) != 1:
        raise ValueError(f'{name} needs one aligned loop')
    branch = 'b.' + condition if arm else {'lt': 'jl', 'gt': 'jg', 'le': 'jle', 'ge': 'jge'}[condition]
    start = code.index(labels[0] + ':')
    end = code.find(f'  {branch} {labels[0]}\n', start)
    if end == -1:
        raise ValueError(f'{name} has no {branch} to the loop head')
    hot = [line.strip() for line in code[start:end].splitlines() if re.match(r'^  [a-z]', line)]
    compare = r'cmp x\d+, (?:x\d+|#0)' if arm else r'cmpq (?:%r\w+|\$0), %r\w+'
    if not hot or not re.fullmatch(compare, hot[-1]):
        raise ValueError(f'{name} must compare directly with its bound: {hot}')
    if any(re.match(r'cmp|j|b\b|[ct]bn?z|bl |call|ldr|str', op) or '(' in op for op in hot[:-1]):
        raise ValueError(f'{name} has an extra test, branch or memory access: {hot}')
    if name in ('subup', 'subdown') and len(hot) != 3:
        raise ValueError(f'{name} expects a step, one operation and a compare: {hot}')


def check_shape(assembly, arm):
    for name, cc in [('subup', 'lt'), ('subdown', 'gt'),
                     ('countup', 'le'), ('countdown', 'ge')]:
        direct(routine(assembly, name), name, arm, cc)
    for name in ('fold', 'back', 'total'):
        if '.p2align 5' in routine(assembly, name):
            raise ValueError(f'{name} should use the endpoints')
    head = 'csel x26,' if arm else 'cmovbq '
    test = r'^  cmp x\d+, #4095\n  b\.hi (\.L\d+)$' if arm else r'^  cmpq \$4095, %r\w+\n  ja (\.L\d+)$'
    for name in ('indexed', 'mixed'):
        code = routine(assembly, name)
        guards = re.findall(test, code, re.M)
        if head in code or len(guards) != 3 or guards[1] != guards[2] or guards[0] == guards[1]:
            raise ValueError(f'{name} needs one run with two endpoint tests and the checked fallback')
    code = routine(assembly, 'cooperative')
    guard = 'cmp sp, x10\n  b.ls ' if arm else 'cmpq 16(%r14), %rsp\n  jbe '
    if guard not in code or head not in code:
        raise ValueError('missing cooperative poll or run end')


def global_counters(cmd, runner, binary, arm, mode):
    folder = binary.parent / (binary.name + '-global')
    folder.mkdir(exist_ok=True)
    bench = Path('scripts/bench/tally')
    subprocess.run([*cmd, '-c', '-o', folder / 'tallyu', bench / 'tallyu.paslang'], check=True)
    program = folder / 'globalfor'
    subprocess.run([*cmd, '-Fu', folder, '-o', program, 'scripts/fixtures/globalfor.paslang'],
                   check=True)
    actual = subprocess.check_output([*runner, program], timeout=60, text=True)
    if actual != '6 4\n6 3\n6 -2\n6 5\n-3 -4\n-3 7\nok\n':
        raise ValueError(f'{program} changed a global counter or accumulator: {actual!r}')
    # Keep both routines separate for inspection. Each XOR uses two
    # endpoint selects. The two main-block loops share one routine.
    if mode == 'inline0':
        assembly = program.with_suffix('.s').read_text()
        select = 'csel ' if arm else 'cmovneq '
        for name, count in [('main', 4), ('unitfold', 2), ('ownfold', 2)]:
            code = routine(assembly, name)
            if '.p2align 5' in code or code.count(select) != count:
                raise ValueError(f'{program} {name} did not fold the global counter')
        if '.p2align 5' not in routine(assembly, 'aliased'):
            raise ValueError(f'{program} folded an accumulator that aliases the counter')


def main():
    cc, native_units, arm_units, qemu, build = map(Path, sys.argv[1:])
    build.mkdir(parents=True, exist_ok=True)
    expected = Path('testdata/plainfor.out').read_bytes()
    for arch, cpu in [('amd64', 'base'), ('amd64', 'native'), ('arm64', 'base'), ('arm64', 'max')]:
        arm = arch == 'arm64'
        runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
        compile_cmd = [cc, '-target', arch, '-cpu', cpu, '-Fu', arm_units if arm else native_units]
        for mode, flags in [('ordinary', []), ('inline0', ['-inline', '0']),
                            ('debug', ['-debug']), ('checkptr', ['-checkptr'])]:
            binary = build / f'{arch}-{cpu}-{mode}'
            subprocess.run([*compile_cmd, *flags, '-o', binary, 'testdata/plainfor.paslang'], check=True)
            if subprocess.check_output([*runner, binary], timeout=60) != expected:
                raise ValueError(f'{binary} changed a counter or result')
            if mode == 'inline0':
                check_shape(binary.with_suffix('.s').read_text(), arm)
            global_counters([*compile_cmd, *flags], runner, binary, arm, mode)
        for name in ('xor', 'carry'):
            binary = build / f'{arch}-{cpu}-{name}'
            source = Path('scripts/bench/plainfor') / (name + '.paslang')
            subprocess.run([*compile_cmd, '-o', binary, source], check=True)
            code = routine(binary.with_suffix('.s').read_text(), 'main')
            if name == 'carry':
                direct(code, name, arm, 'lt')
            elif '.p2align 5' in code:
                raise ValueError('the XOR benchmark should use the endpoints')
        print(f'ok plain counted loops {arch}/{cpu}', flush=True)


if __name__ == '__main__':
    main()
