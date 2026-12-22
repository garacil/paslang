# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise positional IO, mapping ownership and task chains on both CPUs."""
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def blocked(command, trace, call, env, mode):
    # Hold the only P's system thread until another routine's timer has fired.
    tracer = ['strace', '-f', '-o', trace, '-e', 'trace=' + call,
              '-e', 'inject=' + call + ':delay_exit=200ms']
    run = subprocess.run([*tracer, *command, mode], env=env, text=True,
                         capture_output=True, timeout=60)
    lines = trace.read_text().splitlines()
    marker = '4096, 0) = 4096' if call == 'pread64' else 'MADV_POPULATE_WRITE) = 0'
    if (run.returncode or run.stdout != 'ok\n' or
            not any(marker in line and '(DELAYED)' in line for line in lines)):
        raise RuntimeError((run, lines[-12:]))


def check(compiler, units, target, qemu=None):
    env = dict(os.environ, LC_ALL='C', PASLANG_MAXPROCS='1')
    with tempfile.TemporaryDirectory(dir=units) as work:
        data = Path(work) / 'data'
        data.write_bytes(bytes((i * 29 + 17) & 255 for i in range(8211)))
        for cpu in ('base', 'max' if qemu else 'native'):
            binary = Path(work) / cpu
            runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if qemu else []
            command = [*runner, binary, data]
            subprocess.run([compiler, '-Fu', units, '-target', target, '-cpu', cpu,
                            '-o', binary, 'testdata/alignedio.paslang'], check=True, timeout=60)
            for ps in ('1', '4'):
                run = subprocess.run(command, env=dict(env, PASLANG_MAXPROCS=ps,
                                     PASLANG_GCVERIFY='1'), text=True,
                                     capture_output=True, timeout=60)
                lines = run.stdout.splitlines()
                # Linux-user QEMU can reject advice accepted by the guest kernel.
                allowed = ['prefault 0']
                if qemu:
                    allowed.extend(['prefault -22', 'prefault -38'])
                if (run.returncode or run.stderr or len(lines) != 3 or
                        lines[0] not in ('direct ok', 'direct unavailable') or
                        lines[1] not in allowed or lines[2] != 'ok'):
                    raise RuntimeError((target, cpu, ps, run))
            if lines[1] == 'prefault 0':
                subprocess.run([*command, 'ranges'], check=True, env=env,
                               capture_output=True, timeout=60)
            if cpu == 'base' and shutil.which('strace'):
                trace = Path(work) / 'trace'
                for mode in ('read', 'heapread'):
                    blocked(command, trace, 'pread64', env, mode)
                if not qemu:
                    blocked(command, trace, 'madvise', env, 'populate')
                    subprocess.run(['strace', '-f', '-o', trace, '-e', 'trace=madvise',
                                    *command, 'ranges'], check=True, env=env,
                                   capture_output=True, timeout=60)
                    calls = re.findall(r', (\d+), MADV_POPULATE_WRITE', trace.read_text())
                    if list(map(int, calls)) != [16777216, 16777216, 123, 16777216, 16777216]:
                        raise RuntimeError(('prefault lengths', calls))
                    subprocess.run(['strace', '-f', '-o', trace, '-e', 'trace=pread64',
                                    '-e', 'inject=pread64:error=EINTR:when=1', *command],
                                   check=True, env=env, capture_output=True, timeout=60)
                    if 'EINTR (Interrupted system call) (INJECTED)' not in trace.read_text():
                        raise RuntimeError('missing interrupted pread64')
            print(f'ok aligned IO {target} {cpu} {lines[0]}, {lines[1]}, task chains')


if __name__ == '__main__':
    check(*sys.argv[1:])
