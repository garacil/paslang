#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""An independent loopback PostgreSQL v3 peer. No installed server required."""
from base64 import b64encode
from hashlib import md5, pbkdf2_hmac, sha256
from hmac import digest
import socket
import struct
import subprocess
import sys


def i32(n):
    return struct.pack('!i', n)


def i16(n):
    return struct.pack('!h', n)


def message(tag, data=b''):
    return tag + i32(4 + len(data)) + data


def exact(s, n):
    b = bytearray()
    while len(b) < n:
        part = s.recv(n - len(b))
        assert part, ('short input', n, len(b))
        b.extend(part)
    return bytes(b)


def packet(s):
    length, = struct.unpack('!I', exact(s, 4))
    assert 4 <= length < 65536
    return exact(s, length-4)


def response(s):
    assert exact(s, 1) == b'p'
    return packet(s)


def mac(key, data):
    return digest(key, data, 'sha256')


def authenticate(s, mode):
    secret = b'synthetic-only'
    if mode == 'password':
        s.sendall(message(b'R', i32(3)))
        assert response(s) == secret + b'\0'
    if mode == 'md5':
        s.sendall(message(b'R', i32(5) + b'abcd'))
        inner = md5(secret + b'client').hexdigest().encode()
        assert response(s) == b'md5' + md5(inner+b'abcd').hexdigest().encode() + b'\0'
    if mode in ('scram', 'invalid'):
        s.sendall(message(b'R', i32(10)+b'SCRAM-SHA-256\0\0'))
        method, first = response(s).split(b'\0', 1)
        assert method == b'SCRAM-SHA-256' and first[:4] == i32(len(first)-4)
        assert first[4:].startswith(b'n,,n=,r=')
        nonce = first[12:] + b'server'
        challenge = b'r='+nonce+b',s=c2FsdA==,i=4096'
        s.sendall(message(b'R', i32(11)+challenge))
        final = b'c=biws,r='+nonce
        transcript = b','.join([first[7:], challenge, final])
        salted = pbkdf2_hmac('sha256', secret, b'salt', 4096)
        client = mac(salted, b'Client Key')
        sig = mac(sha256(client).digest(), transcript)
        proof = bytes(x ^ y for x, y in zip(sig, client))
        assert response(s) == final+b',p='+b64encode(proof)
        verifier = mac(mac(salted, b'Server Key'), transcript)
        if mode == 'invalid':
            verifier = bytes(32)
        s.sendall(message(b'R', i32(12)+b'v='+b64encode(verifier)))


def login(s, mode):
    s.settimeout(8)
    startup = packet(s)
    assert startup[:4] == i32(196608)
    assert startup[4:].split(b'\0') == [b'user', b'client', b'database', b'postgres',
        b'application_name', b'paslang-test', b'client_encoding', b'UTF8', b'', b'']
    if mode == 'late':
        assert s.recv(1) == b''
        return
    if mode == 'refuse':
        s.sendall(message(b'R', i32(3)))
        assert s.recv(1) == b''
        return
    if mode == 'denied':
        s.sendall(message(b'E', b'C28000\0Mrejected synthetic-only\0\0'))
        return
    authenticate(s, mode)
    if mode != 'invalid':
        s.sendall(message(b'R', i32(0)) + message(b'K', b'pid!key!') +
                  message(b'S', b'client_encoding\0UTF8\0') + message(b'Z', b'I'))


def field(value):
    return i32(-1) if value is None else i32(len(value)) + value


def request(s, params=()):
    parts = []
    for tag in b'PBDES':
        assert exact(s, 1) == bytes([tag])
        parts.append(packet(s))
    parse, bind, describe, execute, sync = parts
    assert parse[:1] == b'\0' and parse.endswith(bytes(3))
    assert bind == bytes(4) + i16(len(params)) + b''.join(map(field, params)) + bytes(2)
    assert (describe, execute, sync) == (b'P\0', bytes(5), b'')
    return parse[1:-3]


def reply(s, tag, status, rows=()):
    data = message(b'1') + message(b'2')
    if rows:
        names = [bytes([97+i])+bytes(19) for i in range(len(rows[0]))]
        data += message(b'T', i16(len(names))+b''.join(names))
        for row in rows:
            data += message(b'D', i16(len(row))+b''.join(map(field, row)))
    else:
        data += message(b'n')
    data += message(b'N', b'Mtesting\0\0') + message(b'C', tag+b'\0') + message(b'Z', status)
    s.sendall(data[:3])
    s.sendall(data[3:])


def run(command, mode):
    with socket.socket() as listener:
        listener.bind(('127.0.0.1', 0))
        listener.listen()
        listener.settimeout(8)
        port = str(listener.getsockname()[1])
        p = subprocess.Popen([*command, mode, port, 'client'], stdout=subprocess.PIPE)
        try:
            expected = b'ok\n'
            with listener.accept()[0] as s:
                login(s, mode)
                if mode == 'late':
                    expected = b'timeout\n'
                elif mode == 'denied':
                    expected = b'denied\n'
                elif mode in ('invalid', 'refuse'):
                    expected = b'refused\n'
                elif mode in ('dead', 'malformed'):
                    assert request(s) == b'SELECT 1'
                    if mode == 'malformed':
                        s.sendall(b'T'+i32(-1))
                    expected = b'discarded\n'
                else:
                    assert request(s) == b'BEGIN READ ONLY'
                    reply(s, b'BEGIN', b'T')
                    assert b'$3::text[]' in request(s, [None, b'', b'{a,b}'])
                    reply(s, b'SELECT 1', b'T', [(None, b'', b'b')])
                    assert b'generate_series' in request(s, [b"a'b"])
                    reply(s, b'SELECT 3', b'T', [(b"a'b", str(i).encode()) for i in range(1, 4)])
                    assert request(s) == b'COMMIT'
                    reply(s, b'COMMIT', b'I')
                    assert request(s) == b'BEGIN'
                    reply(s, b'BEGIN', b'T')
                    assert request(s) == b'SELECT 1/0'
                    s.sendall(message(b'E', b'C22012\0Msynthetic-only\0\0') + message(b'Z', b'E'))
                    assert request(s) == b'ROLLBACK'
                    reply(s, b'ROLLBACK', b'I')
                    assert request(s) == b'SELECT pg_sleep(10)'
                    with listener.accept()[0] as cancel:
                        cancel.settimeout(2)
                        assert packet(cancel) == i32(80877102) + b'pid!key!'
                    assert s.recv(1) == b''
                    with listener.accept()[0] as new:
                        login(new, mode)
                        assert request(new) == b'SELECT 1'
                        reply(new, b'SELECT 1', b'I', [(b'1',)])
                        assert exact(new, 5) == message(b'X')
            result = p.communicate(timeout=10)[0]
            assert result == expected and not p.returncode, (mode, result, p.returncode)
        finally:
            if p.poll() is None:
                p.kill()
                p.wait()


if __name__ == '__main__':
    for name in ('trust', 'password', 'md5', 'scram', 'invalid', 'dead', 'malformed', 'refuse', 'denied', 'late'):
        run(sys.argv[1:], name)
    print('ok PostgreSQL startup, authentication, unnamed queries, errors, cancel and reconnect')
