# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Bound joins and timer races, including the live-clock regression."""
from pathlib import Path
import os
import subprocess
import sys
import tempfile

BAD = [
    ('h := pas F', 'result must match the future'),
    ('n := pas F', 'pas result needs a future'),
    ('h := pas P', 'future needs a function call'),
    ('h := 42', 'does not go into'),
    ('h := other', 'does not go into'),
    ('n := h', 'does not go into'),
    ('WriteLn(Await(n))', 'Await takes one future'),
    ('WriteLn(Await(h, h))', 'Await takes one future'),
    ('Await(h) := 1', 'cannot assign'),
    ('g.Run(@A)', 'parameterless procedure'),
    ('g.Run(@F)', 'parameterless procedure'),
    ('select timeout(2): P; else P; end', 'either timeout or else'),
    ('select timeout(1): P; timeout(2): P; end', 'only one timeout'),
    ('select timeout(2.5): P; end', 'takes an integer'),
]


def check(compiler, units, target, qemu=None):
    env = dict(os.environ, LC_ALL='C')
    for cpu in ('base', 'max' if qemu else 'native'):
        with tempfile.TemporaryDirectory(dir=units) as tmp:
            out = Path(tmp)
            runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if qemu else []
            cc = [compiler, '-Fu', out, '-Fu', units, '-target', target, '-cpu', cpu]
            subprocess.run([*cc, '-c', '-o', out / 'futureunit', 'testdata/futureunit.paslang'],
                           check=True, env=env, timeout=60)
            for inline in ('0', '40'):
                binary = out / 'exercise'
                subprocess.run([*cc, '-inline', inline, '-o', binary, 'testdata/futures.paslang'],
                               check=True, env=env, timeout=60)
                for ps in ('1', '4'):
                    run = subprocess.run([*runner, binary], text=True, capture_output=True,
                                         timeout=45, env=dict(env, PASLANG_MAXPROCS=ps))
                    if run.returncode or run.stdout != 'read failed\nok\n' or run.stderr:
                        raise RuntimeError((target, cpu, inline, ps, run))
            if cpu == 'base':
                # Main and the shared timer heap need no channel selector.
                hello = out / 'hello'
                subprocess.run([*cc, '-o', hello, 'testdata/hello.paslang'],
                               check=True, env=env, timeout=60)
                symbols = subprocess.check_output(['nm', hello], text=True, timeout=10)
                names = {line.split()[-1] for line in symbols.splitlines() if line.strip()}
                extra = names.intersection({'rt_select', 'rt_trysend', 'rt_tryrecv'})
                if extra:
                    raise RuntimeError((target, 'unused select code in hello', sorted(extra)))
                src = out / 'bad.paslang'
                for stmt, diagnostic in BAD:
                    src.write_text(
                        'program bad; var n: Integer; g: TaskGroup; h: future of Integer; '
                        'other: future of string; procedure P; begin end; '
                        'procedure A(x: Integer); begin end; '
                        "function F: string; begin Result := 'text'; end; "
                        'begin ' + stmt + '; end.\n')
                    p = subprocess.run([*cc, '-o', out / 'bad', src], timeout=30,
                                       capture_output=True, text=True, env=env)
                    if p.returncode != 1 or diagnostic not in p.stderr:
                        raise RuntimeError((stmt, diagnostic, p))
            print(f'ok futures {target} {cpu} typed results, task groups and timed select')


if __name__ == '__main__':
    check(*sys.argv[1:])
