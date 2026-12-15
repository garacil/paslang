#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the service library contracts on one scheduler processor."""
import mmap
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def main():
    cc, directory, target, *runner = sys.argv[1:]
    units = Path(directory)
    env = dict(os.environ, PASLANG_MAXPROCS='1')

    def run(*args, expected=None, **extra):
        p = subprocess.run(args, check=True, timeout=150, env={**env, **extra},
                           stdout=subprocess.PIPE if expected else None)
        if expected is not None and p.stdout != expected:
            raise RuntimeError((args, p.stdout, expected))

    with tempfile.TemporaryDirectory(prefix='service-', dir=directory) as tmp:
        work = Path(tmp)
        flags = ['-target', target, '-cpu', 'base', '-Fu', units]
        for name in ('socketbuffers', 'shmviews', 'servicefiles', 'pgclient', 'sqlrollback', 'tlsrenew'):
            binary = work / name
            source = Path('testdata') / (name + '.paslang')
            run(cc, *flags, '-o', binary, source)
            if name in ('socketbuffers', 'shmviews'):
                run(*runner, binary, expected=source.with_suffix('.out').read_bytes())
                if name == 'shmviews':
                    run(*runner, binary, expected=b'ok\n', PASLANG_MAXPROCS='4',
                        PASLANG_GCSTRESS='1', PASLANG_GCVERIFY='1')
                    with tempfile.NamedTemporaryFile(dir='/dev/shm', prefix='paslang-') as fp:
                        fp.truncate(4096)
                        with mmap.mmap(fp.fileno(), 4096) as view:
                            view[17:23] = bytes.fromhex('aa 00 00 00 80 bb')
                            run(*runner, binary, Path(fp.name).name, expected=b'ok\n')
                            assert view[17:23] == bytes.fromhex('aa ff ff ff 7f bb')
            elif name == 'servicefiles':
                run(*runner, binary, work / 'journal')
            else:
                script = Path('scripts') / ('check_' + name + '.py')
                run(sys.executable, '-IB', script, *runner, binary, TLS_IDLE_COUNT='0')
                if name == 'tlsrenew':
                    # Use the same short-epoch method as check_tls_server.py.
                    # Eight application writes must cross two key updates.
                    tls = Path('src/lib/pastls.paslang').read_text()
                    limit = '  Tls13MaxEpochRecords = 16777216;'
                    if tls.count(limit) != 1:
                        raise ValueError('missing TLS epoch limit')
                    local = work / 'pastls.paslang'
                    local.write_text(tls.replace(limit, '  Tls13MaxEpochRecords = 3;'))
                    run(cc, *flags, '-c', '-o', work / 'pastls', local)
                    run(cc, '-Fu', work, *flags, '-o', binary, source)
                    run(sys.executable, '-IB', script, *runner, binary, TLS_IDLE_COUNT='0')
        print('ok service units', target)


if __name__ == '__main__':
    main()
