#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""check_sqlapi.py PROG DIR [QEMU] [--only A,B] [--corpus]: every script of testdata/sqlite run
by PROG (testdata/sqlapi.paslang, the unit sqlite's C interface) on a new
database in DIR, as SQLite 3.54.1 answered it (NAME.out, made by
scripts/sqlapi_oracle.c on SQLite's amalgamation), then again on a
UTF-16LE and a UTF-16BE database (NAME.le.out and NAME.be.out where the
answer is not the UTF-8 one). A group A+B runs its scripts on one
database, in order. With --corpus, the corpora of corpus.tar.xz too,
each script's answer against the SHA-256 of SQLite's in corpus.sha256.
QEMU runs PROG when it is an arm64 program; --only runs the groups whose
first script is named. --jobs N runs independent corpus inputs on separate
databases. A+B groups always retain their original ordering."""

from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
import subprocess
import sys
import tarfile
import tempfile
import time

GROUPS = ('a1 c1 d1 d2 p2a p3 p4 p5 p6+p6b r1+r2+r3 an1+an2 v2 w1 w2 dt1 j1 vac1 bk1 md1 coll1 fn1 params fpd'
          ' m1').split()
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'testdata', 'sqlite')


def run_checked(arguments, directory, evidence, number, label):
    """Record process evidence before any expected-byte/hash comparison.

    Python subprocess.run returns status separately from its output;
    TimeoutExpired carries captured partial bytes (subprocess.py run and
    CompletedProcess.check_returncode). The SQL stdout contract is unchanged.
    """
    folder = os.path.join(evidence, '%04d' % number)
    os.mkdir(folder)
    command = {'argv': arguments, 'cwd': directory, 'timeout_seconds': 900,
               'label': label}
    with open(os.path.join(folder, 'command.json'), 'w') as f:
        json.dump(command, f, indent=2)
        f.write('\n')
    started = time.monotonic()
    status = {'returncode': None, 'timed_out': False, 'launch_error': None}
    output, errors = b'', b''
    try:
        result = subprocess.run(arguments, cwd=directory, capture_output=True, timeout=900)
        output, errors = result.stdout, result.stderr
        status['returncode'] = result.returncode
    except subprocess.TimeoutExpired as error:
        output, errors = error.stdout or b'', error.stderr or b''
        status['timed_out'] = True
    except OSError as error:
        status['launch_error'] = str(error)
    status['elapsed_seconds'] = time.monotonic() - started
    for name, data in (('stdout', output), ('stderr', errors)):
        with open(os.path.join(folder, name), 'wb') as f:
            f.write(data)
    with open(os.path.join(folder, 'status.json'), 'w') as f:
        json.dump(status, f, indent=2)
        f.write('\n')
    if status['timed_out']:
        sys.exit('check_sqlapi: %s timed out after 900 seconds; process evidence: %s' %
                 (label, folder))
    if status['launch_error'] is not None:
        sys.exit('check_sqlapi: %s could not start: %s; process evidence: %s' %
                 (label, status['launch_error'], folder))
    if status['returncode'] != 0:
        sys.exit('check_sqlapi: %s exited %s; process evidence: %s' %
                 (label, status['returncode'], folder))
    return output


def main():
    args = sys.argv[1:]
    jobs = 1
    if '--jobs' in args:
        k = args.index('--jobs')
        if k + 1 == len(args) or not args[k+1].isdigit() or int(args[k+1]) < 1:
            sys.exit('check_sqlapi: --jobs needs a positive integer')
        jobs = int(args[k+1])
        del args[k:k+2]
    groups = GROUPS
    with_corpus = '--corpus' in args
    args = [a for a in args if a != '--corpus']
    if '--only' in args:
        k = args.index('--only')
        names = args[k + 1].split(',')
        groups = [g for g in GROUPS if g.split('+')[0] in names]
        args = args[:k] + args[k + 2:]
    prog, d = os.path.abspath(args[0]), os.path.abspath(args[1])
    run = [os.path.abspath(q) for q in args[2:3]]
    os.makedirs(d, exist_ok=True)
    evidence = tempfile.mkdtemp(prefix='process-', dir=d)
    n = 0
    for g in groups:
        for enc, tag in (('', ''), ('UTF-16le', '.le'), ('UTF-16be', '.be')):
            for f in ('t.db', 't.db-journal', 't.db-wal', 't.db-shm'):
                if os.path.exists(os.path.join(d, f)):
                    os.remove(os.path.join(d, f))
            for k, x in enumerate(g.split('+')):
                for f in ('vac_into.db', 'bk_dest.db', 'bk_dest.db-journal'):
                    if os.path.exists(os.path.join(d, f)):
                        os.remove(os.path.join(d, f))
                args = run + [prog, 't.db', os.path.abspath(os.path.join(SRC, x + '.sql'))]
                if enc and k == 0:
                    args.append(enc)
                got = run_checked(args, d, evidence, n + 1, x + tag)
                want = os.path.join(SRC, x + tag + '.out')
                if not os.path.exists(want):
                    want = os.path.join(SRC, x + '.out')
                if got != open(want, 'rb').read():
                    open(os.path.join(d, x + tag + '.got'), 'wb').write(got)
                    sys.exit('check_sqlapi: %s%s differs from SQLite: diff %s %s' % (
                        x, tag, want, os.path.join(d, x + tag + '.got')))
                n += 1
    # the corpora: each script's answer hashed, SQLite's hash beside it
    corpus = os.path.join(SRC, 'corpus.tar.xz')
    if with_corpus and os.path.exists(corpus):
        cd = os.path.join(d, 'corpus')
        os.makedirs(cd, exist_ok=True)
        with tarfile.open(corpus, 'r:xz') as t:
            t.extractall(cd, filter='data')
        with open(os.path.join(SRC, 'corpus.sha256')) as manifest:
            cases = [line.split() for line in manifest]

        def check_case(case):
            number, (name, want) = case
            # Only the extracted inputs are shared. The non-corpus tests
            # above keep their serial cwd, launcher and evidence contract.
            directory = d
            if jobs > 1:
                directory = tempfile.mkdtemp(prefix='db-', dir=d)
            else:
                for f in ('t.db', 't.db-journal', 't.db-wal', 't.db-shm',
                          'vac_into.db', 'bk_dest.db', 'bk_dest.db-journal'):
                    if os.path.exists(os.path.join(d, f)):
                        os.remove(os.path.join(d, f))
            got = run_checked(run + [prog, 't.db', os.path.join(cd, name + '.sql')],
                              directory, evidence, number, name)
            if hashlib.sha256(got).hexdigest() != want:
                path = os.path.join(directory, name + '.got')
                with open(path, 'wb') as output:
                    output.write(got)
                sys.exit('check_sqlapi: corpus %s differs from SQLite (%s)' % (name, path))

        pending = list(enumerate(cases, n + 1))
        if jobs == 1:
            for case in pending:
                check_case(case)
        else:
            # Start large scripts first. Evidence numbers follow the
            # manifest even if the child processes finish out of order.
            pending.sort(key=lambda c: os.stat(os.path.join(cd, c[1][0] + '.sql')).st_size,
                         reverse=True)
            with ThreadPoolExecutor(max_workers=jobs) as pool:
                for _ in pool.map(check_case, pending):
                    pass
        n += len(cases)
    print('check_sqlapi: %d runs as SQLite answers them' % n)


if __name__ == '__main__':
    main()
