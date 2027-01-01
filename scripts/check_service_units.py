#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the service library contracts on one scheduler processor."""
import mmap
import os
import re
import runpy
from pathlib import Path
import subprocess
import sys
import tempfile


def check_shm_failure(harness, work):
    # The first peer is blocked waiting for the gate when the second
    # fails its handshake. The parent must reap both and remove the file.
    probe = """
import os, sys
with open(sys.argv[1] + sys.argv[5], 'w') as f:
    print(os.getpid(), sys.argv[2], file=f)
print('ready' if sys.argv[5] == '0' else 'failed', flush=True)
sys.stdin.readline()
"""
    cmd = [sys.executable, '-IB', '-c', probe, str(work / 'peer')]
    try:
        harness['run'](cmd, None, (4, 8, 2, 1, 1, 1))
    except RuntimeError as err:
        if err.args[0][0] != 'startup':
            raise
    else:
        raise RuntimeError('accepted failed SHM handshake')
    for i in range(2):
        pid, name = (work / f'peer{i}').read_text().split()
        if (Path('/dev/shm') / name).exists():
            raise RuntimeError('SHM file survived failed handshake')
        try:
            os.waitpid(int(pid), os.WNOHANG)
        except ChildProcessError:
            continue
        raise RuntimeError('SHM peer was not reaped')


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
                    # Check both sides of vector-local inlining. The
                    # alternating calls in CheckLanes must clear every lane.
                    asm = binary.with_suffix('.s').read_text()
                    call = re.compile(r'^\s*(?:call|bl)\s+\S+_10_resetlanes\b', re.M)
                    if call.search(asm):
                        raise RuntimeError('ResetLanes still called with inline enabled')
                    # A hint with a call-free address must leave the
                    # vectors in registers until the end of the loop.
                    body = asm.split('_9_broadcast:', 1)[1].split('.cfi_endproc', 1)[0]
                    if target == 'amd64':
                        hints = ('prefetcht0', 'prefetchw', 'prefetchnta')
                        offset = r'\bprefetchw 8\(%\w+\)'
                        spill = r'\bv?movdqu .*\(%rbp\)'
                    else:
                        hints = ('prfm pldl1keep', 'prfm pstl1keep', 'prfm pldl1strm')
                        offset = r'\bprfm pstl1keep, \[x\d+, #8\]'
                        spill = r'\b(?:ldr|str|ldp|stp) q\d+, .*\[x29'
                    if any(hint not in body for hint in hints):
                        raise RuntimeError('missing cache hint in Broadcast')
                    if not re.search(offset, body):
                        raise RuntimeError('expected a direct word offset for PrefetchWrite(P + 1)')
                    if re.search(spill, body.split(hints[0], 1)[1]):
                        raise RuntimeError('spilled vector after prefetch in Broadcast')
                    control = work / 'shmviews-noinline'
                    run(cc, *flags, '-inline', '0', '-o', control, source)
                    if not call.search(control.with_suffix('.s').read_text()):
                        raise RuntimeError('missing ResetLanes call with -inline 0')
                    run(*runner, control, expected=b'ok\n')
                    if target == 'amd64':
                        prior = asm.split('_5_prior:', 1)[1].split('.cfi_endproc', 1)[0]
                        if prior.count('lock xaddq') != 1 or re.search(
                                r'\b(?:add|sub)q \$1, %rax', prior.split('lock xaddq')[-1]):
                            raise RuntimeError('expected the old word directly from XADD in Prior')
                        body = asm.split('_7_recheck:', 1)[1].split('.cfi_endproc', 1)[0]
                        # Forwarding the preceding store violates AtomicLoad.
                        store = re.search(r'movq %\w+, (0?\(%\w+\))', body)
                        if not store:
                            raise RuntimeError('missing release in Recheck')
                        word = re.escape(store[1])
                        loads = re.findall(rf'(?:mov|add|cmp)q {word}, %', body[store.end():])
                        if len(loads) != 3:
                            raise RuntimeError('expected three acquires after release in Recheck')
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
        run(sys.executable, '-IB', 'scripts/check_memfd.py', cc, units, target, *runner)
        run(sys.executable, '-IB', 'scripts/check_shmnotify.py', cc, units, target, *runner)
        # Run the interprocess protocol without a performance campaign.
        # The largest functional stripe fits in a single MiB.
        bench = Path('scripts/bench/shm')
        harness = runpy.run_path(str(bench / 'measure.py'))
        check_shm_failure(harness, work)
        for cpu in ('base', 'native' if target == 'amd64' else 'max'):
            worker = work / ('shm-' + cpu)
            run(cc, '-target', target, '-cpu', cpu, '-Fu', units,
                '-o', worker, bench / 'shm.paslang')
            if target == 'amd64':
                asm = worker.with_suffix('.s').read_text()
                body = asm.split('_8_exchange:', 1)[1].split('.cfi_endproc', 1)[0]
                # The sender's clock calls surround the vector helper.
                # Its private broadcast must stay in registers.
                if re.search(r'\b(?:call|jmp) .*_10_writelines\b', body):
                    raise RuntimeError('unexpected call to WriteLines')
                for label in ('_8_exchange:', '_9_sendshort:'):
                    block = asm.split(label, 1)[1].split('.cfi_endproc', 1)[0]
                    if re.search(r'\bv?movdqu .*\(%rbp\)', block):
                        raise RuntimeError('spilled private vector in ' + label)
            for case in harness['cases'](True):
                mode, size, count, writers, n, records = case
                if mode == 7 and size > 256:
                    continue
                harness['run']([*runner, worker], None, case)
            # Both sides of the eight-add body, including a partial tail.
            for steps in (1, 7, 8, 9, 17):
                harness['run']([*runner, worker], None, (5, 8, 1, 1, steps, 1))
        print('ok service units', target)


if __name__ == '__main__':
    main()
