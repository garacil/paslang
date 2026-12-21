# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check real recursive calls, stack use, map kinds and recovery on return."""
from collections import Counter
import itertools
import os
from pathlib import Path
import re
import runpy
import subprocess
import sys
import tempfile


def check_orders():
    driver = runpy.run_path('scripts/bench/stackgrow/measure.py')
    for count, rounds in ((3, 48), (4, 24), (4, 48)):
        programs = range(count)
        orders = driver['launch_orders']
        warmups = driver['WARMUPS']
        forward = orders(programs, rounds, False)[warmups:]
        reverse = orders(programs, rounds, True)[warmups:]
        block = list(itertools.permutations(programs))
        if (Counter(forward) != Counter(block * (rounds // len(block))) or
                reverse != [row[::-1] for row in forward[::-1]]):
            raise RuntimeError('unbalanced benchmark orders')


def check_locations(asm, code, arm):
    # The argument has no stack home. Do not describe the callee's register
    # value as its caller's while the self call is in progress.
    label = re.search(r'\.asciz "N"\n  \.long .*\n  \.long (\.L\d+)\n', asm)[1]
    loc = asm.split('\n' + label + ':\n', 1)[1].split('  .quad 0\n  .quad 0\n', 1)[0]
    ranges = re.findall(r'  \.quad (\S+)\n  \.quad (\S+)\n  \.short 1\n  \.byte (\d+)', loc)
    if '0x91' in loc or not ranges or ranges[0][2] != ('80' if arm else '85') or ranges[-1][2] != '81':
        raise RuntimeError(('invalid parameter locations', loc))
    call = code.index(('bl ' if arm else 'call ') + 'p_f.0_4_down')
    if not code.index(ranges[-2][1] + ':') < call < code.index(ranges[-1][0] + ':'):
        raise RuntimeError(('unavailable parameter reported as live', loc))


def check(asm, name, arm, compact):
    sym = f'p_f.0_{len(name)}_{name}'
    code = asm.split('\n' + sym + ':\n', 1)[1].split('\n.text\n', 1)[0]
    call = 'bl ' if arm else 'call '
    frame = 'stp x29, x30, [sp, #-16]!' if arm else 'pushq %rbp'
    extra = 'sub sp, sp,' if arm else 'subq $.Lfr'
    if frame not in code or (extra in code) == compact:
        raise RuntimeError(('unexpected frame', name, code))
    if not compact:
        return
    if code.count(call + sym + '\n') != 1 or code.count(call + 'rt_morestack\n') != 1:
        raise RuntimeError(('missing recursive call or guard', code))
    for target, kind in [(sym, 0), ('rt_morestack', 1)]:
        site = code.split(call + target + '\n', 1)[1].split(':', 1)[0]
        desc = asm.split('  .quad ' + site + ', ', 1)[1].splitlines()[0]
        if '\n' + desc + ':\n  .quad ' + str(kind) + '\n' not in asm:
            raise RuntimeError(('wrong map', name, site, desc))
    span = asm.split('.section pasasync.' + sym + ',', 1)[1]
    start, stop = span.split('  .quad ', 1)[1].splitlines()[0].split(', ')
    live = code.split(start + ':', 1)[1].split(stop + ':', 1)[0]
    if call + sym not in live or 'rt_morestack' in live or re.search(r'\[x29,|\(%rbp\)', live):
        raise RuntimeError(('bad async interval or spill', code))
    guard = 'sub x9, sp, #832' if arm else 'leaq -(0+576)(%rsp), %r11'
    if guard not in code or live.count(frame) != 1 or ('b.lo ' if arm else 'jb ') + stop not in code:
        raise RuntimeError(('bad stack guard', code))
    if name == 'down':
        check_locations(asm, code, arm)
        # Count only the recursive path, skipping the base case and the retry.
        ops = re.findall(r'^  ([a-z].*)$', code, re.M)
        branch = next(i for i, op in enumerate(ops) if op.startswith(('jne ', 'cbnz ')))
        label = ops[branch].split()[-1]
        hot = ops[:branch + 1] + re.findall(r'^  ([a-z].*)$', code.split(label + ':', 1)[1], re.M)
        hot = hot[:hot.index('ret') + 1]
        if len(hot) > 15:
            raise RuntimeError(('too many instructions', hot))


def run(cc, units, target, qemu=None):
    arm = target == 'arm64'
    env = dict(os.environ, LC_ALL='C', PASLANG_MAXPROCS='1')
    with tempfile.TemporaryDirectory(dir=units) as temp:
        wd = Path(temp).resolve()
        runner = [Path(qemu).resolve()] if arm else []
        for cpu in ('base', 'max' if arm else 'native'):
            compiler = [Path(cc).resolve(), '-Fu', Path(units).resolve(), '-target', target, '-cpu', cpu]
            for source, flags in [('scripts/bench/b28stack.paslang', []),
                                  ('testdata/recframe.paslang', ['-inline', '0']),
                                  ('testdata/recframe.paslang', []),
                                  ('testdata/recframe.paslang', ['-debug']),
                                  ('testdata/recframe.paslang', ['-checkptr'])]:
                (wd / 'probe.paslang').write_bytes(Path(source).read_bytes())
                subprocess.run([*compiler, *flags, '-o', 'probe', 'probe.paslang'], cwd=wd,
                               env=env, timeout=90, check=True)
                asm = (wd / 'build/probe.s').read_text()
                if 'b28stack' in source:
                    check(asm, 'down', arm, True)
                    continue
                ordinary = '-debug' in flags or '-checkptr' in flags
                for name in ('sum', 'backwards', 'fold', 'product', 'stride'):
                    check(asm, name, arm, not ordinary)
                for name in ('other', 'half', 'wide'):
                    check(asm, name, arm, False)
                cmd = [*runner, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
                for mode in ({}, dict(PASLANG_GCVERIFY='1', PASLANG_GCPOISON='1', PASLANG_GCSTRESS='1')):
                    proc = subprocess.run([*cmd, wd / 'probe'], env={**env, **mode}, cwd=wd,
                                          capture_output=True, timeout=90)
                    if proc.returncode or proc.stdout != b'ok recframe\n':
                        raise RuntimeError((target, cpu, flags, mode, proc))
    print('ok recursive frames', target)


if __name__ == '__main__':
    check_orders()
    run(*sys.argv[1:])
