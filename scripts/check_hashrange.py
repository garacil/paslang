#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check pointer hash diagnostics before code generation on each target."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def main():
    cc, units, target = sys.argv[1:]
    cases = [
        ('p', 'takes a pointer, a byte count'),
        ('p, 1, 2, 3', 'takes a pointer, a byte count'),
        ('p, 2.5', 'requires an integer'),
        ('p, 2, p', 'requires an integer'),
        ('p, 1, 0.5', 'requires an integer'),
        ('@x, 9', 'pointer outside its object'),
        ('@x + 1, 9223372036854775807', 'pointer outside its object'),
    ]
    with tempfile.TemporaryDirectory(dir=units) as tmp:
        source = Path(tmp) / 'reject.paslang'
        for name in ('Crc32c', 'XxHash3', 'XxHash64'):
            for args, message in cases + [('p, 1', 'safe code cannot hash a raw pointer')]:
                prefix = 'safe ' if message.startswith('safe ') else ''
                source.write_text(f'{prefix}program reject; var p: Pointer; x: Integer;\n'
                                  f'begin WriteLn({name}({args})); end.\n')
                result = subprocess.run(
                    [cc, '-target', target, '-Fu', units, '-o', Path(tmp) / 'test', source],
                    text=True, capture_output=True, timeout=30,
                    env=dict(os.environ, LC_ALL='C', LANGUAGE='C'))
                if result.returncode != 1 or message not in result.stderr:
                    raise SystemExit(f'{source.read_text()}{result}')
    print('ok hash range diagnostics', target)


if __name__ == '__main__':
    main()
