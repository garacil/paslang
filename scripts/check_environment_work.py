#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later; see COPYING. No warranty.
"""Run the base SDK check and verify which evidence it keeps (P724)."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main():
    check = Path(__file__).with_name('check_environment_names.py')
    args = sys.argv[1:]
    root = Path(tempfile.mkdtemp(prefix='environment-work-', dir='build')).resolve()
    env = dict(os.environ, TMPDIR=str(root))

    def run(*options):
        return subprocess.run([sys.executable, '-I', check, *options], env=env,
                              capture_output=True, text=True)

    def require(condition, result):
        if not condition:
            raise RuntimeError(f'environment work check failed in {root}\n{result.stdout}{result.stderr}')

    # A normal run owns only its own subdirectory.
    marker = root / 'keep'
    marker.write_text('untouched')
    result = run(*args)
    require(result.returncode == 0 and 'receipt' not in result.stdout, result)
    require(list(root.iterdir()) == [marker] and marker.read_text() == 'untouched', result)
    print(result.stdout, end='')

    # A host ELF that reliably fails before writing an executable.
    bad = args.copy()
    bad[bad.index('--compiler') + 1] = '/bin/false'
    result = run(*bad)
    dirs = list(root.glob('paslang-environment-names-*'))
    require(result.returncode != 0 and len(dirs) == 1 and str(dirs[0]) in result.stderr, result)
    failure = json.loads((dirs[0] / 'result.json').read_text())
    require(failure['complete'] and not failure['ok'] and failure['work'] == str(dirs[0]), result)
    require(failure['commands'][0]['status'] != 0 and (dirs[0] / '1-compile-base.stderr').is_file(), result)

    # A missing SDK fails before the checker can start a receipt.
    bad = args.copy()
    bad[bad.index('--library') + 1] = str(root / 'missing')
    result = run(*bad)
    early = set(root.glob('paslang-environment-names-*')) - set(dirs)
    require(result.returncode != 0 and len(early) == 1, result)
    directory = early.pop()
    require(str(directory) in result.stderr and 'missing' in (directory / 'error.txt').read_text(), result)

    receipt = root / 'requested.json'
    result = run(*args, '--json', receipt)
    require(result.returncode == 0 and str(receipt) in result.stdout, result)
    saved = json.loads(receipt.read_text())
    work = Path(saved['work'])
    require(saved['ok'] and saved['complete'] and work.parent == root and work != dirs[0], result)
    require((work / 'environmentnames').is_file() and (dirs[0] / 'result.json').is_file(), result)
    shutil.rmtree(root)
    print('ok environment work cleanup, failure evidence and requested receipt')


if __name__ == '__main__':
    main()
