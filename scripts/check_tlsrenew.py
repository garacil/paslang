#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check TLS identity publication and optionally measure established streams."""
import concurrent.futures
import os
from pathlib import Path
import resource
import socket
import ssl
import subprocess
import sys
import time


def check(command, count):
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    tls.check_hostname = False
    tls.verify_mode = ssl.CERT_NONE  # Compare exact fixture leaf bytes below.
    tls.minimum_version = tls.maximum_version = ssl.TLSVersion.TLSv1_3
    files = [Path('testdata/tls') / name for name in ('ec.pem', 'ec.key', 'rsa.pem', 'rsa.key')]
    leaves = [ssl.PEM_cert_to_DER_cert(p.read_text().split('-----END CERTIFICATE-----')[0]
              + '-----END CERTIFICATE-----') for p in files[::2]]
    soft, hard = resource.getrlimit(resource.RLIMIT_NOFILE)
    resource.setrlimit(resource.RLIMIT_NOFILE, (max(soft, count + 64), hard))
    p = subprocess.Popen([*command, *files], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                         text=True)
    clients = []

    def ask(value):
        p.stdin.write(value + '\n')
        p.stdin.flush()
        result = p.stdout.readline().strip()
        assert result, p.poll()
        return result

    def snapshot(accepted, active):
        for _ in range(100):
            a, live, done, heap = map(int, ask('stats').split())
            if (a, live) == (accepted, active):
                rss = int(Path(f'/proc/{p.pid}/status').read_text().split('VmRSS:')[1].split()[0])
                return heap, rss * 1024
            time.sleep(.025)
        raise AssertionError((a, live, done))

    def connect():
        return socket.create_connection(('127.0.0.1', port), 30)

    def verify(raw, index):
        client = tls.wrap_socket(raw, server_hostname='localhost')
        assert client.getpeercert(binary_form=True) == leaves[index]
        return client

    def warm(client):
        client.sendall(b'a')
        data = client.recv(5)
        client.sendall(b'b')
        while len(data) < 40:
            part = client.recv(40-len(data))
            assert part
            data += part
        assert data == b'reply' * 8

    try:
        port = int(p.stdout.readline())
        clients.append(verify(connect(), 0))
        assert ask('bad') == 'False'
        pending = connect()
        snapshot(2, 1)
        assert ask('rotate') == 'True'
        clients.append(verify(connect(), 1))
        clients.append(verify(pending, 0))
        for client in clients:
            warm(client)
        base = snapshot(3, 3)
        if count:
            with concurrent.futures.ThreadPoolExecutor(12) as workers:
                clients.extend(workers.map(lambda i: verify(connect(), 1), range(count)))
                idle = snapshot(count+3, count+3)
                for _ in workers.map(warm, clients[3:]):
                    pass
                warmed = snapshot(count+3, count+3)
            print('count', count, 'live heap and RSS bytes', base, idle, warmed, flush=True)
            for name, pair in [('idle', idle), ('warm', warmed)]:
                print(name, [(x-y)/count for x, y in zip(pair, base)], flush=True)
        for client in clients:
            client.unwrap().close()
        snapshot(count+3, 0)
        p.stdin.write('stop\n')
        p.stdin.flush()
        assert p.wait(15) == 0
        print('ok TLS 1.3 renewal, failed publication, concurrent I/O and close')
    finally:
        for client in clients:
            client.close()
        if p.poll() is None:
            p.kill()
            p.wait()


if __name__ == '__main__':
    check(sys.argv[1:], int(os.environ.get('TLS_IDLE_COUNT', 0)))
