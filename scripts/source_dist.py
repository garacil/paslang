#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Write a reproducible source tarball from the reviewed file list."""

import argparse
import gzip
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
LIST = ROOT / 'MANIFEST'
TOP = {'AUTHORS', 'COPYING', 'COPYING.DOC', 'COPYING.LESSER', 'COPYING.RUNTIME',
       'INSTALL', 'LICENSE-GO', 'LICENSE-UNICODE', 'MANIFEST', 'Makefile',
       'NOTICE', 'README.md', 'configure'}
TREES = {'bootstrap', 'cmd', 'doc', 'docs', 'examples', 'po', 'scripts', 'src', 'testdata'}


def allowed(name):
    parts = Path(name).parts
    return (re.fullmatch(r'[A-Za-z0-9._+#/-]+', name) and Path(name).as_posix() == name
            and all(not p.startswith('.') and p not in ('build', '__pycache__') for p in parts)
            and (name in TOP or (parts[0] in TREES and len(parts) > 1))
            and not name.startswith(('docs/ref/', 'docs/gnu-evaluation/'))
            and not name.endswith(('.sqlite', '.pyc', '.o', '.mo')))


def index():
    # Maintainer operation only. Review the diff before accepting new inputs.
    raw = subprocess.check_output(['git', 'ls-files', '--stage', '-z'], cwd=ROOT)
    entries = {}
    for row in raw.split(b'\0')[:-1]:
        fields, path = row.decode().split('\t', 1)
        mode, _, stage = fields.split()
        if path.startswith(('.', 'docs/ref/')):
            continue
        if stage != '0' or mode not in ('100644', '100755') or not allowed(path):
            raise SystemExit(f'unexpected index entry: {path}')
        entries[path] = mode[-3:]
    return ''.join(f'{entries[p]} {p}\n' for p in sorted(entries))


def sources():
    files = {}
    for line in LIST.read_text(encoding='ascii').splitlines():
        mode, _, name = line.partition(' ')
        if mode not in ('644', '755') or not allowed(name) or name in files:
            raise SystemExit(f'invalid MANIFEST entry: {line}')
        path = ROOT / name
        if path.resolve() != path or not path.is_file():
            raise SystemExit(f'missing or linked source: {name}')
        files[name] = int(mode, 8)
    if list(files) != sorted(files) or not TOP <= files.keys():
        raise SystemExit('MANIFEST is unsorted or incomplete')
    return files


def check_html(work):
    shutil.copyfile(ROOT / 'docs/MANUAL.md', work / 'MANUAL.md')
    subprocess.run([sys.executable, '-IB', ROOT / 'scripts/manual_html.py', work], check=True)
    if (work / 'manual/index.html').read_bytes() != (ROOT / 'docs/manual/index.html').read_bytes():
        raise SystemExit('stale HTML book, run make manual in the source directory')


def release():
    version = subprocess.check_output([ROOT / 'configure', '--version'], text=True).splitlines()[0]
    if not re.fullmatch(r'paslang \d+\.\d+\.\d+', version):
        raise SystemExit('invalid source version')
    return version.replace(' ', '-')


def archive():
    files = sources()
    prefix = release()
    epoch = int(os.environ.get('SOURCE_DATE_EPOCH', '946684800'))
    if not 0 <= epoch < 2**33:
        raise SystemExit('SOURCE_DATE_EPOCH outside the ustar time range')
    target = Path(prefix + '.tar.gz')
    directories = {str(parent) for name in files for parent in (Path(prefix) / name).parents
                   if parent != Path('.')}
    # No host paths, user names, inherited permissions or wall clock times.
    # Publish only once the entire gzip stream has closed successfully.
    with tempfile.TemporaryDirectory(prefix='.dist-', dir='.') as tmp:
        work = Path(tmp)
        check_html(work)
        output = work / target
        with output.open('wb') as stream, gzip.GzipFile(
                filename='', mode='wb', fileobj=stream, compresslevel=6, mtime=0) as zipped:
            with tarfile.open(fileobj=zipped, mode='w|', format=tarfile.USTAR_FORMAT) as tar:
                for name in sorted(directories):
                    item = tarfile.TarInfo(name)
                    item.type, item.mode, item.mtime = tarfile.DIRTYPE, 0o755, epoch
                    tar.addfile(item)
                for name, mode in files.items():
                    item = tarfile.TarInfo(f'{prefix}/{name}')
                    item.mode, item.mtime = mode, epoch
                    with (ROOT / name).open('rb') as src:
                        item.size = os.fstat(src.fileno()).st_size
                        tar.addfile(item, src)
        output.replace(target)
    print(target)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--index', action='store_true', help='print proposed MANIFEST from the Git index')
    if parser.parse_args().index:
        sys.stdout.write(index())
    else:
        archive()
