# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the serial seed chain, then check allocation and the failure path separately."""
import os
from pathlib import Path
import subprocess
import sys


SOURCE = Path('scripts/bench/aggregateidentity/identity.paslang')


def changed(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f'expected one {old!r} in {SOURCE}')
    return source.replace(old, new)


def publication(image, symbol, private):
    body = image.with_suffix('.s').read_text().split(f'_{symbol}:\n', 1)[1].split('.cfi_endproc', 1)[0]
    if private:
        if ('rt_alloc' in body or 'rt_gcstorep' in body or 'v_private.cell.' not in body
                or body.count('v_snapshot') < 3):
            raise ValueError(f'{image}: expected typed publication, reload and clear without allocation')
    elif 'v_private.cell.' in body or 'rt_alloc' not in body or 'rt_gcstorep' not in body:
        raise ValueError(f'{image}: expected ordinary heap storage and barriers')


def zeroes():
    source = ['program zeroes;', 'var bytes: array[0..519] of Byte; i: Integer;', 'begin']
    for size in (256, 257, 287, 288, 511, 512, 513):
        for byte in (0, 115):
            source.extend(['  FillChar(bytes, SizeOf(bytes), 83);',
                           f'  FillChar(bytes[3], {size}, {byte});',
                           '  for i := 0 to High(bytes) do',
                           f'    if (i >= 3) and (i < {size + 3}) then',
                           f'    begin if bytes[i] <> {byte} then Halt(1); end',
                           '    else if bytes[i] <> 83 then Halt(2);'])
    return '\n'.join(source + ["  WriteLn('zeroes ok');", 'end.', ''])


def check(compiler, native, arm, qemu):
    folder = native / 'aggregateidentity-tests'
    folder.mkdir(exist_ok=True)
    env = dict(os.environ, PASLANG_MAXPROCS='1')
    # Keep counters out of the original program. Count only the calls,
    # after argument parsing and before formatting the result.
    source = SOURCE.read_text()
    counted = changed(source, 'program identity;', 'program identity; uses pasheap;')
    counted = changed(counted, 'var i, rounds,', 'var before, after: TGcStats; i, rounds,')
    counted = changed(counted, '  seed := 7;', '  GcReadStats(before);\n  seed := 7;')
    counted = changed(counted, "  WriteLn(rounds, ' ', seed);",
                      "  GcReadStats(after);\n  WriteLn(after.AllocatedBytes - before.AllocatedBytes);")
    counters = folder / 'counted.paslang'
    counters.write_text(counted)
    mismatch = folder / 'mismatch.paslang'
    mismatch.write_text(changed(source, 'holder.Value := @group;', 'holder.Value := nil;'))

    zero = folder / 'zeroes.paslang'
    zero.write_text(zeroes())
    fixture = Path('testdata/privatecell.paslang').read_text()
    for target, cpu in [('amd64', 'base'), ('amd64', 'native'), ('arm64', 'base'), ('arm64', 'max')]:
        a64 = target == 'arm64'
        runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if a64 else []

        def build(path, *flags, profile=cpu):
            output = folder / f'{target}-{profile}-{path.stem}'
            subprocess.run([compiler, '-target', target, '-cpu', profile, '-Fu',
                            arm if a64 else native, *flags, '-o', output, path], check=True)
            return output

        def expect(image, mode, count, text, status=0, **settings):
            run = subprocess.run([*runner, image, mode, str(count)], env=dict(env, **settings),
                                 timeout=60, capture_output=True, text=True)
            if (run.returncode, run.stdout, run.stderr) != (status, text, ''):
                raise ValueError(f'{image} {mode} {count}: {run}')

        image = build(SOURCE)
        publication(image, 'publishedstep', True)
        for mode in ('local', 'global'):
            expect(image, mode, 1, '1 396923760\n')
            expect(image, mode, 65536, '65536 490000440\n')
        expect(image, 'local', 0, '', 2)
        expect(image, 'unknown', 1, '', 2)
        expect(build(mismatch), 'local', 1, '', 3)
        for flags in ([], ['-inline', '0']):
            image = build(counters, *flags)
            for count in (1, 65536):
                for mode in ('local', 'global'):
                    expect(image, mode, count, '0\n', PASLANG_GC='off')
        for case in ('private', 'reader', 'worker', 'indirect', 'recurse', 'overlay', 'alias',
                     'returned', 'retain', 'early', 'throws', 'uncleared'):
            path = folder / (case + '.paslang')
            path.write_text('{$define ' + case.upper() + '}\n' + fixture)
            image = build(path, '-checkptr', '-inline', '0')
            publication(image, 'publish', case == 'private')
            expect(image, case, 0, 'private cell ok\n', PASLANG_GC='off', PASLANG_GCVERIFY='1',
                   PASLANG_GCPOISON='1', PASLANG_MAXPROCS='2' if case == 'reader' else '1')
        expect(build(zero), 'zero', 0, 'zeroes ok\n')
        if not a64 and cpu == 'base':
            # Inspect v3 on every host, including machines that cannot execute it.
            asm = build(SOURCE, profile='v3').with_suffix('.s').read_text()
            body = asm.split('_publishedstep:\n', 1)[1].split('.cfi_endproc', 1)[0]
            if body.count('vmovdqu %ymm0, v_private.cell.') != 16:
                raise ValueError('expected sixteen zero stores for the fixed 512-byte array')
        print(f'ok serial array identity, allocation and observers {target}/{cpu}', flush=True)


if __name__ == '__main__':
    check(*map(Path, sys.argv[1:]))
