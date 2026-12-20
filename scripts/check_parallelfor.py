# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check team reuse, the join, nested and competing loops and invalid headers."""
import os
from pathlib import Path
import subprocess
import sys

BAD = [
    ('i := 1 to 5 do i := 0', 'const parameter'),
    ('i, slot := 1 to 3 do Inc(slot)', 'const parameter'),
    ('i, I := 1 to 8 do WriteLn(i)', 'duplicate identifier'),
    ('i := 2.5 to 4 do WriteLn(i)', 'takes an integer'),
    ('i := 2 to 4 chunk True do WriteLn(i)', 'takes an integer'),
    ("i := 2 to 4 spin 'invalid' do WriteLn(i)", 'takes an integer'),
    ('i := 1 to 4 do break', 'break not in loop'),
    ('i := 1 to 4 do continue', 'continue not in loop'),
    ('i := 1 to 4 workers 1.5 do WriteLn(i)', 'takes an integer'),
    ('i := 1 to 4 workers 3 workers 4 do WriteLn(i)', 'syntax error'),
]


def check(compiler, native, arm, qemu):
    folder = native / 'parallelfor-tests'
    folder.mkdir(exist_ok=True)
    env = dict(os.environ, LC_ALL='C')
    for target, cpu in [('amd64', 'base'), ('amd64', 'native'),
                        ('arm64', 'base'), ('arm64', 'max')]:
        a64 = target == 'arm64'
        runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if a64 else []
        image = folder / f'{target}-{cpu}'
        cmd = [compiler, '-target', target, '-cpu', cpu, '-Fu',
               arm if a64 else native, '-o', image]
        subprocess.run([*cmd, 'testdata/parallelfor.paslang'], check=True, env=env)
        # Also oversubscribe a single CPU. Honor the explicit P limit
        # while disabling the team's active wait on that CPU (P787).
        one_cpu = ['taskset', '-c', str(min(os.sched_getaffinity(0)))]
        for ps, mask in [('1', []), ('2', []), ('4', []), ('4', one_cpu)]:
            env['PASLANG_MAXPROCS'] = ps
            run = subprocess.run([*mask, *runner, image, ps], capture_output=True,
                                 timeout=60, text=True, env=env)
            if run.returncode or run.stdout != 'ok\nchild\n' or run.stderr:
                raise RuntimeError(f'{image} with {ps} Ps: {run}')
        if cpu == 'base':
            # Verify link-time removal on both targets. A plain program
            # needs neither the team routine nor its scheduler entry.
            plain = folder / f'plain-{target}'
            subprocess.run([*cmd[:-1], plain, 'testdata/hello.paslang'], check=True, env=env)
            for binary, required in [(image, True), (plain, False)]:
                symbols = subprocess.check_output(['nm', binary], text=True, env=env)
                # Check the final addresses, including the linker's section
                # placement. Spinners read nproc while their caller updates nlive.
                addresses = {fields[2]: int(fields[0], 16)
                             for fields in map(str.split, symbols.splitlines())
                             if len(fields) == 3 and fields[1] == 'B'}
                live = addresses['rt_nlive']
                if live % 128 or any(addresses[name] // 128 == live // 128
                                     for name in ('rt_nproc', 'rt_maing', 'rt_goidseq')):
                    raise RuntimeError(f'{binary}: rt_nlive shares scheduler storage')
                for name in ('rt_teamwake', 'p_f.11_pasroutines14_pasparallelfor'):
                    if (f' {name}\n' in symbols) != required:
                        raise RuntimeError(f'{binary}: unexpected reachability of {name}')
            for index, (stmt, error) in enumerate(BAD):
                src = folder / f'bad-{target}-{index}.paslang'
                src.write_text(f'program refuse; begin parallel for {stmt}; end.\n')
                bad = subprocess.run([*cmd, src], capture_output=True,
                                     timeout=20, text=True, env=env)
                if bad.returncode != 1 or error not in bad.stderr:
                    raise RuntimeError(f'{src}: expected {error}, got {bad}')
    print('ok parallel for, persistent and competing teams, chunks, exceptions and diagnostics')


if __name__ == '__main__':
    check(*(Path(arg).resolve() for arg in sys.argv[1:]))
