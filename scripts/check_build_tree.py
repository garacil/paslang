#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check configure, replay, SDK installation and cleanup outside the sources."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

SOURCE = Path(__file__).resolve().parents[1]


def run(directory, *args, fail=False):
    # The outer suite has its own compiler, install directories and make flags.
    env = {k: v for k, v in os.environ.items()
           if k not in ('MAKEFLAGS', 'MAKEOVERRIDES', 'MFLAGS', 'MAKEFILES', 'PASLANG_LIB')}
    result = subprocess.run(args, cwd=directory, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True)
    if bool(result.returncode) != fail:
        raise RuntimeError(f'{args} in {directory} exited {result.returncode}\n{result.stdout}')
    return result.stdout


def check(work, target, qemu):
    first, second = work / 'first', work / 'second'
    first.mkdir()
    second.mkdir()
    configure = SOURCE / 'configure'
    # A failed configuration must leave the caller's own Makefile in place.
    own = second / 'Makefile'
    own.write_text('keep\n')
    run(second, configure, fail=True)
    assert own.read_text() == 'keep\n' and not (second / 'src').exists()
    own.unlink()
    link = second / 'config.mk'
    link.symlink_to(work / 'untouched')
    run(second, configure, fail=True)
    assert link.is_symlink() and not link.exists()
    link.unlink()
    run(second, configure, '--srcdir=missing', fail=True)
    run(second, configure, '--srcdir=' + os.path.relpath(SOURCE, second),
        '--prefix=/opt/other', "--with-label=two words and a '")
    config = (second / 'config.mk').read_bytes()
    (second / 'config.mk').unlink()
    own.unlink()
    run(work, second / 'config.status')
    assert own.samefile(SOURCE / 'Makefile') and (second / 'config.mk').read_bytes() == config
    assert b'prefix = /opt/other\n' in config

    prefix = work / 'sdk'
    options = ['--enable-arm64'] if target == 'arm64' else []
    run(first, configure, f'--prefix={prefix}', *options)
    run(work, first / 'config.status')
    assert (first / 'src').samefile(SOURCE / 'src')
    run(first, 'make', 'all')
    if target == 'amd64':
        # The scripts link points at the sources. A compiler launched by a
        # test must still run in the build tree, even with writable sources.
        evidence = first / 'build' / 'focus'
        run(first, sys.executable, '-B', 'scripts/check_uint32_focus.py',
            './bin/paslangc', './build', '--target', target, '--case', 'uint32memxor',
            '--out', evidence)
        commands = json.loads((evidence / 'results.json').read_text())['commands']
        assert commands and all(Path(cmd['cwd']) == first for cmd in commands)
    assert not (second / 'bin').exists() and not (second / 'build').exists()
    for staged in (False, True):
        # Exercise the normal relative SDK layout and a split layout.
        flags = [f'QEMU_A64={qemu}'] if qemu else []
        if staged:
            dest = work / 'stage'
            flags += [f'DESTDIR={dest}', 'prefix=/opt/sdk', 'bindir=/opt/tools',
                      'libdir=/opt/units', 'docdir=/opt/book', 'localedir=/opt/translations',
                      'infodir=/opt/info', 'INSTALL_INFO=missing-install-info-for-test']
            base = dest / 'opt'
            tools, units, book = base / 'tools', base / 'units/paslang', base / 'book'
        else:
            base = prefix
            tools, units, book = base / 'bin', base / 'lib/paslang', base / 'share/doc/paslang'
        run(first, 'make', '-o', 'all', 'install', *flags)
        info = base / ('info' if staged else 'share/info')
        manual = info / 'paslang.info'
        assert manual.read_bytes() == (SOURCE / 'doc/paslang.info').read_bytes()
        directory = info / 'dir'
        registered = not staged and shutil.which('install-info')
        if registered:
            run(first, 'make', 'install-info', *flags)
            assert directory.read_bytes().count(b'* paslang: (paslang).') == 1
            with directory.open('ab') as stream:
                stream.write(b'\nOther\n* other: (other). Local manual.\n')
        else:
            assert not directory.exists()
        log = run(first, 'make', 'installcheck', *flags)
        assert f'ok environment names {target}' in log
        for program in ('paslangc', 'pasdbg'):
            assert (tools / program).read_bytes() == (first / 'bin' / program).read_bytes()
        assert (book / 'NOTICE').read_bytes() == (SOURCE / 'NOTICE').read_bytes()
        profile = units / ('aarch64/v8.2+crypto' if target == 'arm64' else 'v3')
        if not staged:
            objects = [profile / 'pasroutines.o']
            if target == 'amd64':
                objects.append(units / 'v3+sha/pashash.o')
            for obj in objects:
                saved = obj.rename(obj.with_suffix('.saved'))
                log = run(first, 'make', 'installcheck', *flags, fail=True)
                assert f'missing or empty installed level object {obj}' in log
                saved.rename(obj)
        locale = base / ('translations' if staged else 'share/locale')
        domain = locale / 'es/LC_MESSAGES'
        assert (domain / 'paslang.mo').read_bytes() == (first / 'build/locale/es/LC_MESSAGES/paslang.mo').read_bytes()
        keep = {tools / 'other', units / 'other.pi', profile / 'other.o', book / 'other', domain / 'other.mo'}
        for path in keep:
            path.write_text('keep\n')
        run(first, 'make', 'uninstall', *flags)
        if registered:
            contents = directory.read_bytes()
            assert b'* paslang:' not in contents and b'* other: (other).' in contents
            directory.unlink()
        assert {p for p in base.rglob('*') if p.is_file()} == keep
        assert all(p.read_text() == 'keep\n' for p in keep)

    # A missing optional helper is fine. A failed index update must surface.
    run(second, 'make', 'install-info', f'DESTDIR={work}/failed',
        'INSTALL_INFO=false', fail=True)
    keep = first / 'other'
    keep.write_text('keep\n')
    run(first, 'make', 'distclean')
    assert list(first.iterdir()) == [keep] and keep.read_text() == 'keep\n'
    assert own.samefile(SOURCE / 'Makefile') and (second / 'config.mk').read_bytes() == config
    # A user replacing an input link must keep their replacement.
    replacement = second / 'README.md'
    replacement.unlink()
    replacement.symlink_to(keep)
    run(second, 'make', 'distclean')
    assert list(second.iterdir()) == [replacement] and replacement.samefile(keep)


if __name__ == '__main__':
    target = sys.argv[1]
    qemu = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else None
    with tempfile.TemporaryDirectory(dir='build', prefix='check-build-') as name:
        check(Path(name).resolve(), target, qemu)
    print(f'ok separate build, replay, installed SDK and selective cleanup {target}')
