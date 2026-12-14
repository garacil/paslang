#!/usr/bin/env python3
"""Check that each executable owns its assembly, object, script and link recipe."""
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys
import tempfile


def check(compiler, units, target, runner, work):
    linker = 'aarch64-linux-gnu-ld' if runner else 'ld'
    flags = [compiler, '-Fu', units, '-target', target, '-cpu', 'base']
    suffixes = ('.s', '.o', '.ld', '.link')

    def run(args, status=0):
        result = subprocess.run(args, cwd=work, capture_output=True, timeout=60)
        assert result.returncode == status, (args, result)
        if not status:
            assert not result.stderr, (args, result.stderr)
        return result

    def build(case):
        source, output = case
        args = ['-o', output] if output else []
        report = run([*flags, '-build-inputs', *args, source + '.paslang']).stdout
        assert bytes(work / (source + '.paslang')) in report
        name = output or 'a.out'
        base = 'build/' + Path(name).name if Path(name).parent == Path('.') else name
        for ext in suffixes:
            path = work / (base + ext)
            assert path.stat().st_size and bytes(path) not in report, path
        return name, base, source

    def verify(name, base, source):
        exe = work / name
        expected = (source + '\n').encode()
        assert run([*runner, exe]).stdout == expected
        assert source + '.paslang' in (work / (base + '.s')).read_text()
        args = (work / (base + '.link')).read_text().splitlines()
        assert args[:6] == ['-o', name, '--gc-sections', '-T', base + '.ld', base + '.o'], args
        exe.unlink()
        run([linker, *args])
        assert run([*runner, exe]).stdout == expected

    for source in ('one', 'two'):
        (work / (source + '.paslang')).write_text(
            f"program {source}; begin WriteLn('{source}'); end.\n")
    for folder in ('out.1/', ''):
        cases = [('one', folder + 'app-1.2'), ('two', folder + 'app-1.3')]
        with ThreadPoolExecutor(max_workers=2) as pool:
            outputs = list(pool.map(build, cases))
        for output in outputs:
            verify(*output)
        for ext in suffixes:
            assert not (work / (folder or 'build/') / ('app-1' + ext)).exists()
    verify(*build(('one', '')))
    verify(*build(('two', '.hidden')))
    verify(*build(('one', './app-1.4')))
    verify(*build(('two', 'out.1/app name.5')))
    verify(*build(('one', 'out.1/v8.1-plain')))

    # A rejected request must also leave a previous build's files intact.
    def snapshot():
        return {p: p.stat().st_mtime_ns for p in work.rglob('*') if p.is_file()}

    before = snapshot()
    for name in ('out.1/app-1.2', 'app-1.3'):
        for ext in suffixes:
            path = name + ext
            result = run([*flags, '-o', path, 'two.paslang'], 1)
            assert not result.stdout
            assert result.stderr == f'paslangc: reserved output suffix for executable: {path}\n'.encode()
            assert before == snapshot()

    (work / 'u.paslang').write_text('unit u; interface implementation end.\n')
    for source, exts in [('one', ('.s', '.o')), ('u', ('.s', '.o', '.pi'))]:
        for version in ('1', '2'):
            name = 'out.1/' + source + '.' + version
            run([*flags, '-c', '-o', name, source + '.paslang'])
            for ext in exts:
                assert (work / (name + ext)).stat().st_size
            assert not (work / (name + '.link')).exists()
        for suffix in (*exts, '.paslang'):
            name = 'out.1/' + source + suffix + '.1'
            run([*flags, '-c', '-o', name + suffix, source + '.paslang'])
            for ext in exts:
                assert (work / (name + ext)).stat().st_size
    print('ok output names and independent relinking', target)


if __name__ == '__main__':
    compiler, build, qemu = (Path(arg).resolve() for arg in sys.argv[1:])
    for target, units, runner in [('amd64', build, []), ('arm64', build / 'a64', [qemu, '-cpu', 'max'])]:
        with tempfile.TemporaryDirectory(dir=build, prefix='output-names-') as folder:
            check(compiler, units, target, runner, Path(folder))
