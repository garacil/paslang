# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""P861. Check the transfer, guard, return PC and live frames on both targets."""
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


def symbol(name):
    return f'p_f.0_{len(name)}_{name}'


def body(asm, name):
    return asm.split('\n' + symbol(name) + ':\n', 1)[1].split('\n.text\n', 1)[0]


def check_code(asm, arm, optimized):
    call, jump = ('bl ', 'b ') if arm else ('call ', 'jmp ')
    frame = 'stp x29, x30' if arm else 'pushq %rbp'
    for name, dest in [('local', 'accept'), ('parameter', 'grow'), ('overflowargs', 'many')]:
        code = body(asm, name)
        if frame not in code or call + symbol(dest) not in code:
            raise RuntimeError(('lost a required frame', code))
    for name, dest in [('forwardaddress', 'accept'), ('pair', 'grow'), ('through', 'fail')]:
        code = body(asm, name)
        if not optimized:
            if frame not in code or call + symbol(dest) not in code:
                raise RuntimeError(('lost an instrumented call', code))
            continue
        guard = 'sub x9, sp, #832' if arm else 'leaq -(0+576)(%rsp), %r11'
        transfer = jump + symbol(dest)
        if frame in code or guard not in code or transfer not in code or '  ret' in code:
            raise RuntimeError(('expected a guarded tail branch', code))
        # The span for signal stops must exclude the guard and its retry.
        span = asm.split('.section pasasync.' + symbol(name) + ',', 1)[1]
        start, slow = span.split('  .quad ', 1)[1].splitlines()[0].split(', ')
        probes = [guard, ('b.lo ' if arm else 'jb ') + slow, start + ':', transfer,
                  slow + ':', call + 'rt_morestack', jump + symbol(name)]
        order = [code.index(part) for part in probes]
        if order != sorted(order):
            raise RuntimeError(('unsafe stop range', code))
        sites = re.findall(r'^(\.Lgm\d+):', code, re.M)
        if len(sites) != 1:
            raise RuntimeError(('expected only the entry map', code))
        desc = asm.split('  .quad ' + sites[0] + ', ', 1)[1].splitlines()[0]
        if '\n' + desc + ':\n  .quad 1\n' not in asm:
            raise RuntimeError(('wrong entry map', desc))
    if optimized:
        for name in ('accept', 'checkzero'):
            code = body(asm, name)
            if frame in code or 'rt_morestack' in code or '  ret' not in code:
                raise RuntimeError(('expected a leaf', code))


def check(compiler, units, target, qemu=None):
    text = Path('testdata/statictail.paslang').read_text()
    arm = target == 'arm64'
    env = dict(os.environ, LC_ALL='C', PASLANG_MAXPROCS='1', PASLANG_ASYNCPREEMPTOFF='1')
    for cpu in ('base', 'max' if arm else 'native'):
        with tempfile.TemporaryDirectory(dir=units) as tmp:
            root = Path(tmp).resolve()
            source = root / 'probe.paslang'
            source.write_text(text)
            cc = [Path(compiler).resolve(), '-Fu', Path(units).resolve(),
                  '-target', target, '-cpu', cpu, '-inline', '0']
            runner = [Path(qemu).resolve(), '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
            for flags in ([], ['-debug'], ['-checkptr']):
                subprocess.run([*cc, *flags, '-o', 'probe', source.name], cwd=root,
                               check=True, env=env, timeout=90)
                check_code((root / 'build/probe.s').read_text(), arm, not flags)
                for args, status, output in [([], 0, '4\n'), (['nil'], 31, ''),
                                              (['word'], 32, ''), (['trace'], 1, '')]:
                    err = ''
                    if args == ['trace']:
                        sites = ['raise EProbe.Create', 'Fail(@right)', "then Through"]
                        raised, wrapper, caller = [text[:text.index(s)].count('\n') + 1 for s in sites]
                        err = f'paslang: uncaught raise in the main routine: EProbe, raised at line {raised}\n'
                        if flags:
                            err += f'  called at line {wrapper}\n'
                        err += f'  called at line {caller}\n'
                    proc = subprocess.run([*runner, root / 'probe', *args], cwd=root, env=env,
                                          capture_output=True, text=True, timeout=30)
                    if (proc.returncode, proc.stdout, proc.stderr) != (status, output, err):
                        raise RuntimeError((target, cpu, flags, proc))
                if not flags:
                    stress = dict(env, PASLANG_MAXPROCS='4', PASLANG_ASYNCPREEMPTOFF='0',
                                  PASLANG_GCSTRESS='1')
                    proc = subprocess.run([*runner, root / 'probe'], cwd=root, env=stress,
                                          capture_output=True, check=True, timeout=60)
                    if proc.stderr or proc.stdout != b'4\n':
                        raise RuntimeError((target, cpu, proc))
            print('ok static tail', target, cpu, 'guards, GC, progress, exceptions and traceback')


if __name__ == '__main__':
    check(*sys.argv[1:])
