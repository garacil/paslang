#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a native SDK from the shipped seed and test it in a private prefix."""
import filecmp
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

SOURCE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SOURCE / 'scripts'))
from check_notices import NOTICES


def require(condition, message):
    if not condition:
        raise SystemExit('check-offline: ' + message)


def compare(obj, prefix, arm):
    """Derive the expected files from the build, never from the installation."""
    build = obj / 'build'
    units = build / 'a64' if arm else build
    library = Path('lib/paslang/aarch64' if arm else 'lib/paslang')
    expected = {Path('bin') / name: obj / 'bin' / name for name in ('paslangc', 'pasdbg', 'pasbind')}
    expected[Path('share/info/paslang.info')] = SOURCE / 'doc/paslang.info'
    for name in NOTICES:
        expected[Path('share/doc/paslang') / name] = SOURCE / name
    for po in (SOURCE / 'po').glob('*.po'):
        catalog = Path('locale') / po.stem / 'LC_MESSAGES/paslang.mo'
        expected[Path('share') / catalog] = build / catalog
    objects = list(units.glob('v*/*.o'))
    for interface in units.glob('*.pi'):
        objects.extend((interface, interface.with_suffix('.o')))
    for path in objects:
        expected[library / path.relative_to(units)] = path

    actual = set()
    for path in prefix.rglob('*'):
        require(not path.is_symlink(), f'unexpected installed link {path}')
        if not path.is_dir():
            require(path.is_file(), f'unexpected installed entry {path}')
            actual.add(path.relative_to(prefix))
    # install-info creates a directory index which has no build-tree copy.
    index = Path('share/info/dir')
    if shutil.which('install-info', path=os.defpath):
        require(index in actual and (prefix / index).read_bytes().count(b'* paslang: (paslang).') == 1,
                'missing or duplicate Info entry')
        actual.remove(index)
        print('ok Info directory entry')
    differences = actual ^ expected.keys()
    require(not differences, f'unexpected or missing files {sorted(differences)}')
    for name, original in expected.items():
        require(filecmp.cmp(original, prefix / name, shallow=False), f'installed bytes differ for {name}')
    print(f'ok {len(expected)} installed files match, including {len(objects)} unit files')
    return prefix / library


def example(name, client, compiler, library, env):
    source = SOURCE / (name + '.paslang')
    program = client / source.stem
    subprocess.run([compiler, '-cpu', 'base', '-o', program, source],
                   cwd=client, env=env, check=True, timeout=180)
    link = program.with_suffix('.link').read_text().splitlines()
    objects = [(client / item).resolve(strict=True) for item in link if item.endswith('.o')]
    require(program.with_suffix('.o') in objects and library / 'pasroutines.o' in objects
            and all(p == program.with_suffix('.o') or p.parent == library for p in objects),
            f'{name} did not link exclusively against the installed SDK')
    result = subprocess.run([program], cwd=client, env=dict(env, PASLANG_MAXPROCS='1'),
                            capture_output=True, check=True, timeout=60)
    require(result.stdout == source.with_suffix('.out').read_bytes() and not result.stderr,
            f'{name} output differs, stdout={result.stdout!r} stderr={result.stderr!r}')
    print(f'ok {name} with one processor and installed units')
    print(result.stdout.decode(), end='')


def check(work):
    obj, prefix, client = work / 'obj', work / 'sdk', work / 'client'
    obj.mkdir()
    client.mkdir()
    # Ignore the outer make's bindir, cross flags, custom host and SDK overrides.
    env = dict(PATH=os.defpath, LC_ALL='C.UTF-8', HOME=str(work), TMPDIR=str(work))

    def run(*command):
        print('+', *command, flush=True)
        lines = []
        with subprocess.Popen(command, cwd=obj, env=env, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, text=True) as process:
            for line in process.stdout:
                print(line, end='', flush=True)
                lines.append(line.rstrip('\n'))
        require(process.returncode == 0, f'{command[0]} exited with {process.returncode}')
        return lines

    print(f'uid={os.geteuid()} path={os.defpath} python={sys.version.split()[0]}')
    run('uname', '-srm')
    for tool in ('make', '/usr/bin/as', '/usr/bin/ld', 'msgfmt', 'install'):
        run(tool, '--version')
    run(SOURCE / 'configure', '--version')
    run(SOURCE / 'configure', f'--prefix={prefix}')
    arm = os.uname().machine in ('arm64', 'aarch64')
    seed = SOURCE / 'bootstrap' / ('seed-arm64.tar.xz' if arm else 'seed-amd64.tar.xz')
    print(f'{seed.name} sha256={hashlib.sha256(seed.read_bytes()).hexdigest()}')
    log = run('make', 'all')
    require('boot compiler: the seed' in (obj / 'config.log').read_text().splitlines()
            and 'stage paslangc via ./build/seed/paslangc' in log
            and log.count('ok stage') == 2 and 'paslangc by itself, for native' in log,
            'expected a seed build and two successful compiler stages')
    run('make', '-o', 'all', 'install')
    run('make', 'installcheck')
    library = compare(obj, prefix, arm)
    compiler = prefix / 'bin/paslangc'
    for tool in (compiler, prefix / 'bin/pasdbg', prefix / 'bin/pasbind'):
        run(tool, '--version')
    for name in ('examples/pasroutines/cond', 'testdata/chanany'):
        example(name, client, compiler, library, env)


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(prefix='offline-', dir='build') as directory:
        check(Path(directory).resolve())
    print('ok offline installation')
