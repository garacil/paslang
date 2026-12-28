#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the portable Go reference cases and concurrent portal tests."""
import gzip
import os
from pathlib import Path
import subprocess
import sys

compiler, build, arch, *runner = sys.argv[1:]
data = Path('testdata')
requests = gzip.decompress((data/'regexprmodel.in.gz').read_bytes())
expected = gzip.decompress((data/'regexprmodel.out.gz').read_bytes())
count = expected.count(b'\n')
if count != 7978 or requests.count(b'\n') != 3*count:
    raise SystemExit('incomplete RegExpr fixture')
for cpu in ('base', 'native' if arch == 'amd64' else 'max'):
    prefix = runner + ['-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if runner else []
    for case in ('regexprtest', 'regexprmodel'):
        binary = Path(build)/(case+'-'+arch+'-'+cpu)
        subprocess.run([compiler, '-Fu', build, '-target', arch, '-cpu', cpu,
                        '-checkptr', '-o', binary, data/(case+'.paslang')], check=True)
        oracle = case == 'regexprmodel'
        if not oracle:
            env = dict(os.environ, PASLANG_MAXPROCS='1', PASLANG_GC='off', PASLANG_GCSTRESS='0')
            cold = subprocess.run([*prefix, binary, 'cold'], stdout=subprocess.PIPE,
                                  timeout=60, check=True, env=env)
            if cold.stdout != b'cold compile ok\n':
                raise SystemExit(f'{binary} failed cold compile check')
        want = expected if oracle else (data/(case+'.out')).read_bytes()
        result = subprocess.run([*prefix, binary], input=requests if oracle else b'',
                                stdout=subprocess.PIPE, timeout=240, check=True,
                                env=dict(os.environ, PASLANG_MAXPROCS='4', PASLANG_GCVERIFY='1'))
        if result.stdout != want:
            binary.with_suffix('.got').write_bytes(result.stdout)
            lines = zip(want.splitlines(), result.stdout.splitlines())
            bad = next((i for i, (a, b) in enumerate(lines, 1) if a != b), 'end')
            raise SystemExit(f'{binary} differs at line {bad}')
    print(f'ok RegExpr {arch}/{cpu}, {count} Go cases and concurrent searches')
