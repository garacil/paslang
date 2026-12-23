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
         'inspect': 'LOCALREAD', 'direct': 'DIRECTREAD',
         'alias': 'ALIASREAD', 'overlay': 'FIELDOVERLAY', 'worker': 'READER'}
count = 8 * 24

for target, cpu in profiles:
    out = build / f'{target}-{cpu}'
    out.mkdir(parents=True, exist_ok=True)
    arm = target == 'arm64'
    units = arm_units if arm else native_units
    runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
    # P835. Force a dense template pass in the unchecked build. Only
    # address comparisons and writable byte addresses detached after
    # transfer can coexist with a scoped mapping. A reference to actual
    # data must survive heap collection and stack growth.
    for size, flags in ((1024, ['-checkptr']), (65539, [])):
        expected_sum = sum(size + 65 + i % 26 for i in range(count))
        for case, symbol in cases.items():
            name = case if flags else 'dense-' + case
            source = out / (name + '.paslang')
            source.write_text(('{$define ' + symbol + '}\n' if symbol else '') +
                              fixture.replace('Bytes = 1024;', f'Bytes = {size};'))
            executable = out / name
            subprocess.run([compiler, '-target', target, '-cpu', cpu, *flags, '-Fu', units,
                            '-o', executable, source], cwd=out, check=True)
            symbols = subprocess.check_output(['nm', executable], text=True)
            scoped = not flags and case in ('identity', 'reverse', 'interior')
            if ('p_f.7_pasheap9_batchcopy' in symbols) != scoped:
                raise ValueError(f'{executable} chose the wrong copy path')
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
                        elif hold == 'all' and scoped and case == 'interior':
                            # The exposed row must detach onto the ordinary heap.
                            if not size <= charged < 2 * size:
                                raise ValueError(f'{executable}: detached row charged {charged} bytes')
                        elif hold == 'all' and scoped:
                            # P836. These 192 owners fit in one private region.
                            # The final walk in the program checks every value.
                            if charged != 0:
                                raise ValueError(f'{executable}: heap copies in a dense batch ({charged} bytes)')
                        elif hold == 'all' and charged < count * size:
                            raise ValueError(f'{executable} {hold}: missing live copies ({charged} bytes)')
    print(f'ok published copy {target}/{cpu}', flush=True)
