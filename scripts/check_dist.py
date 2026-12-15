#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check every source member, then rebuild and redistribute without Git."""
import argparse
import hashlib
import os
import shutil
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
import source_dist as dist
from check_build_tree import run


def digest(path):
    return hashlib.sha256(path.read_bytes()).digest()


def verify(archive, work, prefix):
    files = dist.sources()
    required = {'bootstrap/seed-amd64.tar.xz', 'bootstrap/seed-arm64.tar.xz',
                'bootstrap/README.md', 'scripts/bootstrap_seed.py', 'scripts/check_seeds.py',
                'scripts/reproduce_seeds.py', 'scripts/check_bootstrap.sh',
                'doc/paslang.info', 'doc/paslang.texi', 'doc/paslang.txt', 'doc/texinfo.tex',
                'docs/MANUAL.md', 'docs/manual/index.html', 'po/es.po', 'po/paslang.pot',
                'scripts/source_dist.py', 'scripts/check_dist.py', 'scripts/check_offline.py',
                'testdata/hello.paslang'}
    assert required <= files.keys()
    directories = {p for name in files for p in (Path(prefix) / name).parents if p != Path('.')}
    expected = {Path(prefix) / name: mode for name, mode in files.items()}
    expected.update(dict.fromkeys(directories, 0o755))
    with tarfile.open(archive, mode='r:gz') as tar:
        for member in tar:
            path = Path(member.name)
            assert member.name == path.as_posix() and path in expected, path
            assert member.mode == expected.pop(path) and member.uid == member.gid == 0, path
            assert member.mtime == int(os.environ.get('SOURCE_DATE_EPOCH', '946684800'))
            assert member.isdir() if path in directories else member.isfile()
    assert not expected
    run(work, 'tar', '-xzf', archive)
    tree = work / prefix
    for name in files:
        assert digest(tree / name) == digest(dist.ROOT / name), name
    assert not (tree / '.git').exists()
    print(f'ok source archive {prefix}, {len(files)} regular files verified', flush=True)
    return tree


def check(work, archive_only, offline):
    prefix = dist.release()
    filename = prefix + '.tar.gz'
    if archive_only or offline:
        run(work, sys.executable, '-IB', dist.ROOT / 'scripts/source_dist.py')
    archive = (work if archive_only or offline else Path.cwd()) / filename
    tree = verify(archive, work, prefix)
    if archive_only:
        return
    if offline:
        log = run(tree, 'make', 'check-offline')
        assert 'ok offline installation' in log
        assert not list((tree / 'build').iterdir())
        print(log, end='')
        return

    def snapshot():
        return {p.relative_to(tree): (p.stat().st_mode, digest(p) if p.is_file() else None)
                for p in tree.rglob('*')}

    before = snapshot()
    stage = work / 'stage'
    dest = f'DESTDIR={stage}'
    run(tree, './configure', '--prefix=/opt/paslang', '--infodir=/opt/info',
        '--localedir=/opt/locale', '--htmldir=/opt/html', '--pdfdir=/opt/pdf',
        '--dvidir=/opt/dvi', '--psdir=/opt/ps')
    run(tree, 'make', 'all')
    compiler = digest(tree / 'bin/paslangc')
    run(tree, 'make', '-o', 'all', 'install', dest)
    run(tree, 'make', 'installcheck', dest)
    base = stage / 'opt'
    assert digest(base / 'info/paslang.info') == digest(tree / 'doc/paslang.info')
    assert (base / 'locale/es/LC_MESSAGES/paslang.mo').is_file()
    formats = ['html', 'pdf', 'dvi', 'ps']
    assert all(not (base / ext).exists() for ext in formats)
    run(tree, 'make', '-j2', dest, *('install-' + fmt for fmt in formats))
    for ext in formats:
        name = 'paslang.' + ext
        assert digest(base / ext / name) == digest(tree / 'build/doc' / name)
        (base / ext / 'keep').write_bytes(b'local')
    run(tree, 'make', 'uninstall', dest)
    assert {p for p in base.rglob('*') if p.is_file()} - {base / 'info/dir'} == {
        base / ext / 'keep' for ext in formats}
    assert all((base / ext / 'keep').read_bytes() == b'local' for ext in formats)
    print('ok staged Info, catalog, HTML, PDF, DVI, PostScript and selective removal', flush=True)

    # Even extra files inside a distributed source directory must stay local.
    extra = tree / 'scripts/unlisted.py'
    extra.write_text('# unlisted\n')
    run(tree, 'make', 'dist')
    extra.unlink()
    assert digest(tree / filename) == digest(archive)
    (tree / filename).unlink()
    run(tree, 'make', 'mostlyclean')
    assert not (tree / 'build').exists() and (tree / 'config.mk').exists()
    run(tree, 'make', 'all')
    assert digest(tree / 'bin/paslangc') == compiler
    run(tree, 'make', 'clean')
    assert not (tree / 'bin').exists() and (tree / 'config.status').exists()
    run(tree, 'make', 'distclean')
    assert snapshot() == before, 'distclean changed the source tree'
    run(tree, './configure', '--prefix=/opt/paslang')
    if shutil.which('etags'):
        run(tree, 'make', 'TAGS')
        tags = (tree / 'TAGS').read_bytes()
        assert b'PaslangVersion' in tags and b'src/compiler/pashelp.paslang,' in tags
    run(tree, 'make', 'maintainer-clean')
    assert snapshot() == before, 'maintainer-clean changed the source tree'
    print('ok identical compiler and source archive, all four clean targets', digest(archive).hex())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--archive-only', action='store_true')
    mode.add_argument('--offline', action='store_true', help='also test the extracted native SDK')
    args = parser.parse_args()
    Path('build').mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='distcheck-', dir='build') as name:
        check(Path(name).resolve(), args.archive_only, args.offline)
