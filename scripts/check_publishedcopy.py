# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check retained values and actual buffer reuse with a published array address."""
import os
from pathlib import Path
import subprocess
import sys


compiler, native_units, arm_units, qemu, build = (Path(arg).resolve() for arg in sys.argv[1:])
fixture = Path('testdata/publishedcopy.paslang').read_text()
profiles = [('amd64', 'base'), ('amd64', 'native'), ('arm64', 'base'), ('arm64', 'max')]
# Separate translations keep a real observer in a different program from an
# identity-only observer. The exact same paired passes exercise every path.
cases = {'identity': '', 'reverse': 'REVERSE', 'interior': 'INTERIOR',
         'direct': 'DIRECTREAD', 'alias': 'ALIASREAD', 'overlay': 'FIELDOVERLAY', 'worker': 'READER'}
size = 1024
count = 8 * 24
expected_sum = sum(size + 65 + i % 26 for i in range(count))

for target, cpu in profiles:
    out = build / f'{target}-{cpu}'
    out.mkdir(parents=True, exist_ok=True)
    arm = target == 'arm64'
    units = arm_units if arm else native_units
    runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
    for case, symbol in cases.items():
        source = out / (case + '.paslang')
        source.write_text(('{$define ' + symbol + '}\n' if symbol else '') + fixture)
        executable = out / case
        subprocess.run([compiler, '-target', target, '-cpu', cpu, '-checkptr', '-Fu', units,
                        '-o', executable, source], cwd=out, check=True)
        for hold in ('all', 'ring'):
            for stack in ('still', 'move'):
                env = dict(os.environ, PASLANG_MAXPROCS='2' if case == 'worker' else '1',
                           PASLANG_GC='off', PASLANG_GCVERIFY='1', PASLANG_GCPOISON='1')
                result = subprocess.check_output([*runner, executable, hold, stack], env=env,
                                                 text=True, timeout=60).splitlines()
                charged, checksum = map(int, result[0].split())
                if checksum != expected_sum or result[1:] != ['published copy ok']:
                    raise ValueError(f'{executable} {hold}/{stack}: {result}')
                if stack == 'still':
                    if hold == 'ring' and case in ('identity', 'reverse', 'interior'):
                        if not 0 < charged < count * size // 4:
                            raise ValueError(f'{executable}: ring charged {charged} bytes')
                    elif hold == 'all' and charged < count * size:
                        raise ValueError(f'{executable} {hold}: missing live copies ({charged} bytes)')
    print(f'ok published copy {target}/{cpu}', flush=True)
