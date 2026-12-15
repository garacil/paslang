#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Test local information requests and both pasdbg socket modes."""

from contextlib import contextmanager
import os
from pathlib import Path
import re
import select
import socket
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
compiler, debugger, build = (Path(arg).resolve() for arg in sys.argv[1:4])
runner = [Path(sys.argv[4]).resolve(), '-cpu', 'cortex-a53'] if len(sys.argv) > 4 else []
client = [*runner, debugger]
usage = b'Usage: pasdbg [--] SOCKET [COMMAND [ARG ...]]'
greeting = b'paslang debugger: help for the commands\n'


def run(command, status=0):
    before = set(os.listdir())
    r = subprocess.run(command, input=b'', capture_output=True, timeout=15)
    assert set(os.listdir()) == before, command
    assert r.returncode == status, (command, r.returncode, r.stdout, r.stderr)
    if status:
        assert not r.stdout and r.stderr.startswith(b'pasdbg: '), r
        return r.stderr
    assert not r.stderr, r
    return r.stdout


@contextmanager
def listener(name):
    with socket.socket(socket.AF_UNIX) as server:
        server.settimeout(10)
        server.bind(name)
        server.listen()
        try:
            yield server
        finally:
            if name:
                os.unlink(name)


def local_options():
    # A connection stays queued even if the client closes it immediately.
    # Run in a private directory with real sockets named after the options.
    version = run([*runner, compiler, '--version'])
    release = re.fullmatch(rb'paslangc (\d+\.\d+\.\d+)', version.splitlines()[0])[1]
    license_lines = version[version.index(b'Copyright (C) '):]
    assert b'License GPLv3+' in license_lines and b'NO WARRANTY' in license_lines
    report = b'Report bugs to: ' + re.search(rb'<([^<> ]+@[^<> ]+)>', (root/'AUTHORS').read_bytes())[1]
    for flag in ('--help', '-h', '--version', '-v', '--bad', '--help=topic', '-x', '--'):
        with listener(flag) as server:
            if flag in ('--help', '-h'):
                text = run([*client, flag])
                assert all(c in '\n\t' or c.isprintable() for c in text.decode('utf-8'))
                assert text.startswith(usage + b'\n') and report in text.splitlines()
                assert all(word in text for word in (b'--help', b'--version', b'@name', b'interactive'))
                assert run([*client, flag, '--version', 'ignored']) == text
            elif flag in ('--version', '-v'):
                text = run([*client, flag])
                assert text == b'pasdbg (paslang) ' + release + b'\n' + license_lines
                assert run([*client, flag, '--help', 'ignored']) == text
            else:
                assert usage in run([*client, flag], 2)
            assert not select.select([server], [], [], 0)[0], flag

    for args in ([], [''], ['--', ''], ['x' * 108], ['--unknown', 'help'],
                 ['peer', ''], ['peer', 'run', 'one\ntwo'], ['peer', 'help\r']):
        with listener('peer') as server:
            err = run([*client, *args], 2)
            assert usage in err and b'pasdbg --help' in err, args
            assert not select.select([server], [], [], 0)[0], args
    assert b'cannot connect' in run([*client, 'absent', 'help'], 1)

    configure = root / 'configure'
    info = run([configure, '--version'])
    assert info.splitlines()[0] == b'paslang ' + release
    assert info.splitlines()[1] == license_lines.splitlines()[0]
    assert b'License GPLv3+' in info and b'NO WARRANTY' in info
    assert run([configure, '--srcdir=' + str(root), '--version', '--ignored']) == info
    assert report in run([configure, '--help']).splitlines()


def exchange(name, args, requests, expected, *, end_options=False, reply=b'ok\n', spanish=False):
    with listener(name) as server:
        address = name or '@' + server.getsockname()[1:].decode()
        argv = [*client, *(['--'] if end_options else []), address, *args]
        env = os.environ.copy()
        if spanish:
            env.update(LC_ALL='es_ES.UTF-8', LANGUAGE='es', PASLANG_LOCALEDIR=str(build / 'locale'))
        with subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, env=env) as proc:
            try:
                if not args:
                    proc.stdin.write(b'q\n')
                    proc.stdin.flush()
                conn, _ = server.accept()
                with conn, conn.makefile('rb') as lines:
                    conn.settimeout(10)
                    conn.sendall(greeting)
                    for request in requests:
                        assert lines.readline() == request + b'\n', argv
                        conn.sendall(reply)
                    conn.shutdown(socket.SHUT_WR)
                    assert lines.read(1) == b'', argv
                out, err = proc.communicate(timeout=10)
                start = greeting
                if spanish and not args:
                    start = 'depurador de paslang. Escribe help para ver las órdenes\n'.encode()
                assert out == start + expected, (argv, out, err)
                if not reply:
                    assert proc.returncode == 1 and b'incomplete exchange' in err, (argv, err)
                else:
                    assert proc.returncode == 0 and not err, (argv, err)
            finally:
                if proc.poll() is None:
                    proc.kill()


with tempfile.TemporaryDirectory(prefix='pasdbg-cli-', dir=build) as work:
    previous = Path.cwd()
    try:
        os.chdir(work)
        local_options()
        exchange('peer', ['help'], [b'help'], b'ok\n')
        exchange('peer', ['help'], [b'help'], b'', reply=b'')
        error = b'error: unknown request\n'
        exchange('peer', ['unknown'], [b'unknown'], error, reply=error)
        # Raw wire data remain verbatim even if a line matches a gettext id.
        exchange('peer', ['unknown'], [b'unknown'], error, reply=error, spanish=True)
        exchange('peer', ['run', 'Keep%1'], [b'run Keep%1'], b'Usage:\nok\n',
                 reply=b'Usage:\nok\n', spanish=True)
        console_es = ('el programa está en ejecución. Usa break para fijar un punto de interrupción '
                      'o stop para detener todas las rutinas\n(pasdbg) q\n').encode()
        exchange('peer', [], [b'stopped', b'quit'], console_es, spanish=True)
        exchange('', ['run', 'one', 'two', '--help', '--version', '--'],
                 [b'run one two --help --version --'], b'ok\n')
        exchange('--help', ['--version'], [b'--version'], b'ok\n', end_options=True)
        console = b'the program runs: break sets a break, stop stops every routine\n(pasdbg) q\n'
        exchange('', [], [b'stopped', b'quit'], console)
        exchange('--version', [], [b'stopped', b'quit'], console, end_options=True)
    finally:
        os.chdir(previous)
print('ok pasdbg CLI', 'arm64' if runner else 'amd64', '(local options, configure, errors, commands and console)')
