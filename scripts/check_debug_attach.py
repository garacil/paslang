# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Drive a real attached console against a Unix peer that controls the last reply."""

import socket
import subprocess
import sys

GREETING = b"paslang debugger: help for the commands\n"
STOP = b"g1 stopped at main example.paslang:26\n"
SOURCE = b"26\t  work;\nok\n"
INITIAL = STOP + b"=>   26    work;\n"
END = b"the program ended\n"
ERROR = b"error: g1 is not stopped\n"


def session(commands, exchanges, expected, *, refuse_next_write=False):
    # Each exchange starts a fresh connection, including after 'run'.
    with socket.socket(socket.AF_UNIX) as listener:
        listener.settimeout(15)
        listener.bind("")  # Linux assigns a unique abstract socket.
        listener.listen()
        name = "@" + listener.getsockname()[1:].decode()
        with subprocess.Popen([*sys.argv[1:], name], stdin=subprocess.PIPE,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as proc:
            try:
                proc.stdin.write(commands)
                proc.stdin.flush()
                for exchange in exchanges:
                    conn, _ = listener.accept()
                    with conn, conn.makefile("rb") as requests:
                        conn.settimeout(10)
                        conn.sendall(GREETING)
                        for i, (request, reply) in enumerate(exchange):
                            if reply is None:
                                # Close with unread data. Linux resets the connection.
                                got = conn.recv(1024, socket.MSG_PEEK)
                                if got != request + b"\n":
                                    raise AssertionError((commands, request, got))
                                break
                            got = requests.readline()
                            if got != request + b"\n":
                                raise AssertionError((commands, request, got))
                            if refuse_next_write and i == len(exchange) - 1:
                                # Shut down reads before the reply can trigger another request.
                                conn.shutdown(socket.SHUT_RD)
                            conn.sendall(reply)
                transcript = proc.communicate(timeout=10)[0]
                if proc.returncode or transcript != GREETING + INITIAL + expected:
                    raise AssertionError((commands, proc.returncode, transcript, expected))
            finally:
                if proc.poll() is None:
                    proc.kill()


stopped = [(b"stopped", STOP + b"ok\n")]
source = (b"list example.paslang:26 1", SOURCE)
start = stopped + [source]
quit_session = (b"quit", b"ok\n")
for key, command in [(b"c", b"continue"), (b"s", b"step"), (b"n", b"next")]:
    resume = command + b" g1"
    prompt = b"(pasdbg) " + key + b"\n"
    session(key + b"\n", [start + [(resume, b"")]], prompt + END)
    session(key + b"\n", [start + [(resume, b"ok\n"), (b"wait 200", b"")]], prompt + END)
    session(key + b"\nq\n", [start + [(resume, ERROR), quit_session]], prompt + ERROR + b"(pasdbg) q\n")
    # A timeout followed by a stop returns to the prompt. An empty line repeats the command.
    again = [(resume, b"ok\n"), (b"wait 200", b"error: nothing stopped in 200 ms\n"),
             (b"wait 200", b"stopped g1 at main example.paslang:26\nok\n"), source]
    session(key + b"\n\n", [start + again + [(resume, b"")]], prompt + INITIAL + b"(pasdbg) \n" + END)

session(b"q\n", [start + [quit_session]], b"(pasdbg) q\n")
# A failed resume write and a failed wait after an acknowledged resume differ.
session(b"c\n", [start], b"(pasdbg) c\n", refuse_next_write=True)
session(b"c\n", [start + [(b"continue g1", None)]], b"(pasdbg) c\n")
session(b"c\n", [start + [(b"continue g1", b"ok\n")]], b"(pasdbg) c\n" + END, refuse_next_write=True)
session(b"c\n", [start + [(b"continue g1", b"unexpected\n")]], b"(pasdbg) c\nunexpected\n")
session(b"c\n", [start + [(b"continue g1", b"error: truncated")]], b"(pasdbg) c\n")
session(b"vars\n", [start + [(b"vars g1 0", b"")]], b"(pasdbg) vars\n")
session(b"run x\nq\n", [start + [(b"run x", b"")], start + [quit_session]],
        b"(pasdbg) run x\nthe program started again\n" + INITIAL + b"(pasdbg) q\n")
print("ok debug attach reply order, stops, errors, quit and restart")
