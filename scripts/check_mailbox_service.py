#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the replies of the mailbox service, without a speed threshold.

    check_mailbox_service.py COMMAND...    the service and what runs it
"""
import json
from pathlib import Path
import socket
import subprocess
import sys
import tempfile

SESSIONS = 40


class Client:
    def __init__(self, port, number, key='dGhlIHNhbXBsZSBub25jZQ=='):
        self.socket = socket.create_connection(('127.0.0.1', port), 60)
        self.stream = self.socket.makefile('rb')
        self.socket.sendall(f'GET /session/{number} HTTP/1.1\r\nHost: test\r\nUpgrade: websocket\r\n'
                            f'Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\n\r\n'.encode())
        self.status = self.stream.readline().split()[1]
        self.head = b''
        while (line := self.stream.readline()) not in (b'\r\n', b''):
            self.head += line

    def frame(self, opcode, data):
        mask = b'\x11\x82\x43\xfe'
        size = bytes([128 | len(data)]) if len(data) < 126 else b'\xfe' + len(data).to_bytes(2, 'big')
        self.socket.sendall(bytes([128 | opcode]) + size + mask + bytes(b ^ mask[i & 3] for i, b in enumerate(data)))

    def send(self, **request):
        self.frame(1, json.dumps(request).encode())

    def read(self):
        first, size = self.stream.read(2)
        if size >= 126:
            size = int.from_bytes(self.stream.read(2 if size == 126 else 8), 'big')
        return first & 15, self.stream.read(size)

    def get(self):
        opcode, data = self.read()
        assert opcode == 1, (opcode, data)
        return json.loads(data)

    def close(self):
        self.stream.close()
        self.socket.close()


def check(port, journal):
    clients = [Client(port, i) for i in range(SESSIONS)]
    for c in clients:
        assert c.status == b'101' and b'Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=\r\n' in c.head
    for path in (3, 6000, 'x'):         # taken, out of range, not a number
        refused = Client(port, path)
        assert refused.status == b'400'
        refused.close()

    # Every session writes to the next one at once, a small body or a large one.
    for i, c in enumerate(clients):
        c.send(t='signal', id=f's{i}', to=(i + 1) % SESSIONS, body='é"\\' + 'b' * (3000 * (i % 2)))
    for i, c in enumerate(clients):
        got = [c.get(), c.get()]
        got.sort(key=lambda m: m['t'] == 'signal')
        j = (i - 1) % SESSIONS
        assert got == [{'id': f's{i}', 't': 'sent'},
                       {'t': 'signal', 'from': j, 'id': f's{j}', 'body': 'é"\\' + 'b' * (3000 * (j % 2))}], got
    clients[0].send(t='signal', id='nobody', to=5000, body='')
    assert clients[0].get() == {'id': 'nobody', 't': 'offline'}

    for i, c in enumerate(clients):
        c.send(t='read', id=f'r{i}', to=i * 150)
    for i, c in enumerate(clients):
        reply = c.get()
        record = reply.pop('record')
        assert reply == {'id': f'r{i}', 't': 'record'}
        assert (record['session'], record['name'], record['active']) == (i * 150, f'user{i * 150}@example.org', i < 32)
        assert len(set(record['keys'])) == 4 and all(len(k) == 44 for k in record['keys'])

    # Two clients fill a box of a third, which gets one page for each deposit.
    count = 70
    for n in range(count):
        for i in (33, 34):
            clients[i].send(t='deposit', id=f'd{i}-{n}', to=7, text=f'text {n}')
        for i in (33, 34):
            assert clients[i].get() == {'id': f'd{i}-{n}', 't': 'stored'}
    seen = [f'seed{7 * 64 + n}' for n in range(64)]
    for _ in range(2 * count):
        page = clients[7].get()
        ids = [item['id'] for item in page['items']]
        assert page['t'] == 'page' and len(ids) == 64 and ids[:-1] == seen[-63:], ids
        seen.append(ids[-1])
    assert sorted(seen[64:]) == sorted(f'd{i}-{n}' for i in (33, 34) for n in range(count))
    lines = [json.loads(line) for line in journal.read_text().splitlines()]
    assert [line['id'] for line in lines] == seen[64:] and {line['to'] for line in lines} == {7}
    assert all(line['id'] == f'd{line["from"]}-{line["text"][5:]}' for line in lines)

    clients[1].frame(9, b'ping')
    assert clients[1].read() == (10, b'ping')
    for c, data in ((clients[1], b'{"t":"read"'), (clients[2], b'{"t":"other","id":"x","to":1}'),
                    (clients[3], b'{"t":"read","id":"x","to":6000}'), (clients[4], b'{"t":"deposit","id":"x","to":32}'),
                    (clients[5], b'[]')):
        c.frame(1, data)
        assert c.read() == (8, b'') and c.stream.read() == b''
    clients[0].send(t='signal', id='gone', to=1, body='')
    assert clients[0].get() == {'id': 'gone', 't': 'offline'}
    again = Client(port, 1)             # a closed session can come back
    again.send(t='read', id='last', to=0)
    assert again.get()['id'] == 'last'
    for c in clients + [again]:
        c.close()


def main():
    with tempfile.TemporaryDirectory() as directory:
        journal = Path(directory) / 'journal'
        service = subprocess.Popen([*sys.argv[1:], journal], stdout=subprocess.PIPE, text=True)
        try:
            word, port = service.stdout.readline().split()
            assert word == 'ready'
            check(int(port), journal)
            assert service.poll() is None
        finally:
            service.kill()
            service.wait()
            service.stdout.close()
    print(f'ok mailbox service, {SESSIONS} sessions')


if __name__ == '__main__':
    main()
