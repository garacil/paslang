#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version. See COPYING.
"""P879. Keep an observer while successive guests reuse writer queues."""

import os
import socket
import subprocess
import sys
import time


def expect(stream, want):
    got = stream.readline()
    if got != want:
        raise RuntimeError(f"termd expected {want!r}, received {got!r}")


def connect(name, server):
    with socket.socket(socket.AF_UNIX) as sock:
        sock.settimeout(10)
        deadline = time.monotonic() + 10
        while True:
            try:
                sock.connect("\0" + name)
                break
            except ConnectionRefusedError:
                if server.poll() is not None or time.monotonic() >= deadline:
                    raise
                time.sleep(0.01)
        return sock.makefile("rwb", buffering=0)


def exercise(name, server):
    with connect(name, server) as observer:
        expect(observer, b"welcome guest1, type help\n")
        observer.write(b"name observer\n")
        expect(observer, b"you are observer\n")
        for number in range(2, 152):
            with connect(name, server) as guest:
                expect(guest, f"welcome guest{number}, type help\n".encode())
                user = f"user{number}".encode()
                guest.write(b"name " + user + b"\nsay " + user + b"\n")
                expect(guest, b"you are " + user + b"\n")
                expect(guest, b"said\n")
                expect(observer, b"[" + user + b"] " + user + b"\n")
                # Alternate an abrupt disconnect and a full drain.
                if number % 2:
                    guest.write(b"echo end\nquit\n")
                    expect(guest, b"end\n")
                    expect(guest, b"bye\n")
                    expect(guest, b"")
        observer.write(b"quit\n")
        expect(observer, b"bye\n")
        expect(observer, b"")


if __name__ == "__main__":
    address = f"termd-{os.getpid()}-{time.monotonic_ns()}"
    env = dict(os.environ, PASLANG_MAXPROCS="4", PASLANG_GCSTRESS="13")
    command = [*sys.argv[2:], sys.argv[1], "-unix", "@" + address]
    with subprocess.Popen(command, env=env, stdout=subprocess.DEVNULL) as child:
        try:
            exercise(address, child)
        finally:
            child.terminate()
            try:
                child.wait(timeout=10)
            except subprocess.TimeoutExpired:
                child.kill()
                raise
    print("ok terminal session isolation")
