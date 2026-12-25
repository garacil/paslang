#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check passhm between independent processes, including failure cleanup."""
import fcntl
import os
import resource
import select
import signal
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path


def limit_size():
    # Allow memfd_create, then force ftruncate to return EFBIG.
    signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
    resource.setrlimit(resource.RLIMIT_FSIZE, (4096, 4096))


@contextmanager
def worker(cmd, *args, fds=(), stress=False, limited=False):
    env = dict(os.environ, PASLANG_MAXPROCS='1')
    if stress:
        env.update(PASLANG_MAXPROCS='4', PASLANG_GCSTRESS='1', PASLANG_GCVERIFY='1')
    with subprocess.Popen([*cmd, *args], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          pass_fds=fds, env=env, preexec_fn=limit_size if limited else None) as p:
        try:
            yield p
        finally:
            if p.poll() is None:
                p.kill()
            p.wait(timeout=10)


def line(p, expected=None):
    if not select.select([p.stdout], [], [], 25)[0]:
        raise TimeoutError(p.args)
    value = p.stdout.readline().strip()
    if not value:
        raise RuntimeError((p.args, 'unexpected EOF', p.wait(timeout=3)))
    if expected is not None and value != expected:
        raise RuntimeError((p.args, value, expected))
    return value


def resume(p):
    p.stdin.write(b'go\n')
    p.stdin.flush()


def finish(p):
    data, _ = p.communicate(timeout=10)
    if p.returncode or data != b'ok\n':
        raise RuntimeError((p.args, p.returncode, data))


def resources(p, views):
    root = Path('/proc') / str(p.pid)
    name = '/memfd:paslang'
    maps = [s for s in (root / 'maps').read_text().splitlines() if name in s]
    if len(maps) != views or any(s.split()[1] != 'rw-s' for s in maps):
        raise RuntimeError(('unexpected shared mappings', p.args, maps))
    for fd in (root / 'fd').iterdir():
        try:
            target = os.readlink(fd)
        except FileNotFoundError:
            continue
        if name in target:
            raise RuntimeError(('leaked descriptor', p.args, target))


def exchange(cmd, order):
    with worker(cmd, 'creator') as owner:
        fd, address = map(int, line(owner).split())
        path = f'/proc/{owner.pid}/fd/{fd}'
        if os.readlink(path) != '/memfd:paslang (deleted)' or os.stat(path).st_size != 8193:
            raise RuntimeError('expected an anonymous file of exactly 8193 bytes')
        # The harness alone duplicates the descriptor across exec.
        with open(path, 'rb', buffering=0) as ro:
            if os.fstat(ro.fileno()).st_mode & 0o111:
                raise RuntimeError('executable memfd')
            seals = fcntl.F_SEAL_GROW | fcntl.F_SEAL_SHRINK | fcntl.F_SEAL_SEAL
            if fcntl.fcntl(ro, fcntl.F_GET_SEALS) & seals != seals:
                raise RuntimeError('missing size seals')
            with worker(cmd, 'readonly', str(ro.fileno()), fds=(ro.fileno(),)) as reader:
                finish(reader)
        with open(path, 'r+b', buffering=0) as duplicate:
            extra = duplicate.fileno()
            with worker(cmd, 'peer', str(extra), str(address), order, fds=(extra,)) as peer:
                duplicate.close()
                if int(line(peer)) == address:
                    raise RuntimeError('both views have the same guest address')
                resume(owner)
                line(owner, b'sent')
                # Neither process nor the harness still holds a descriptor.
                resources(owner, 1)
                resources(peer, 1)
                resume(peer)
                line(peer, b'sent')
                if order == 'killed':
                    peer.kill()
                    if peer.wait(timeout=5) != -signal.SIGKILL:
                        raise RuntimeError('peer did not die from SIGKILL')
                elif order == 'first':
                    resume(peer)
                    finish(peer)
                resume(owner)
                finish(owner)
                if order == 'last':
                    resume(peer)
                    finish(peer)


def main():
    cc, units, target, *runner = sys.argv[1:]
    with tempfile.TemporaryDirectory(dir=units) as tmp:
        for cpu in ('base', 'native' if target == 'amd64' else 'max'):
            binary = Path(tmp) / 'memfd'
            subprocess.run([cc, '-target', target, '-cpu', cpu, '-Fu', units,
                            '-o', binary, 'testdata/memfd.paslang'], check=True, timeout=30)
            cmd = [*runner, binary]
            with worker(cmd, 'zero') as p:
                finish(p)
            for mode in ('check', 'stress', 'limit'):
                with worker(cmd, mode, stress=mode == 'stress', limited=mode == 'limit') as p:
                    line(p, b'ready')
                    resources(p, 0)
                    resume(p)
                    finish(p)
            for order in ('first', 'last', 'killed'):
                exchange(cmd, order)
            # Exercise the vector loop and both short tails. No timing
            # comparisons are made by the test suite.
            subprocess.run([cc, '-target', target, '-cpu', cpu, '-Fu', units,
                            '-o', binary, 'scripts/bench/memfd/memfd.paslang'],
                           check=True, timeout=30)
            for size in (8, 120, 128, 136, 4096, 65536, 1048576):
                output = subprocess.check_output([*cmd, str(size), '3'], timeout=15)
                if int(output.split()[0]) != size // 8 * 15:
                    raise RuntimeError((size, output))
            print('ok memfd', target, cpu)


if __name__ == '__main__':
    main()
