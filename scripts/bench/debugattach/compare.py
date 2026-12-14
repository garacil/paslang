# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Time the last reply on a live Unix socket, through the console's end message."""

import argparse
import csv
import os
from pathlib import Path
import signal
import socket
import statistics
import subprocess
import sys
import time

PROMPT = (b"paslang debugger: help for the commands\ng1 stopped at main example.paslang:26\n"
          b"=>   26    work;\n(pasdbg) c\n")


def check(actual, expected):
    if actual != expected:
        raise ValueError(f"expected {expected!r}, received {actual!r}")


def measure(program, ack, client_cpu):
    with socket.socket(socket.AF_UNIX) as server:
        server.bind("")
        server.listen()
        name = "@" + server.getsockname()[1:].decode()
        command = ["taskset", "-c", str(client_cpu), program, name]
        with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
            try:
                signal.alarm(10)
                proc.stdin.write(b"c\n")
                proc.stdin.flush()
                client, _ = server.accept()
                with client, client.makefile("rb") as req:
                    client.sendall(b"paslang debugger\n")
                    check(req.readline(), b"stopped\n")
                    client.sendall(b"g1 stopped at main example.paslang:26\nok\n")
                    check(req.readline(), b"list example.paslang:26 1\n")
                    client.sendall(b"26\t  work;\nok\n")
                    check(req.readline(), b"continue g1\n")
                    check(proc.stdout.read(len(PROMPT)), PROMPT)
                    start = time.perf_counter_ns()
                    if ack:
                        client.sendall(b"ok\n")
                        check(req.readline(), b"wait 200\n")
                    client.shutdown(socket.SHUT_WR)
                    line = proc.stdout.readline()
                    elapsed = time.perf_counter_ns() - start
                    check(line, b"the program ended\n")
                    check(req.read(), b"")
                check(proc.communicate()[0], b"")
                check(proc.returncode, 0)
                return elapsed
            finally:
                signal.alarm(0)
                if proc.poll() is None:
                    proc.kill()


def timeout(*_):
    raise TimeoutError("attached session stalled")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--rounds", type=int, default=120)
    parser.add_argument("--cpu", type=int, required=True)
    parser.add_argument("--client-cpu", type=int, required=True)
    args = parser.parse_args()
    if args.rounds < 4:
        parser.error("at least four rounds are required")
    signal.signal(signal.SIGALRM, timeout)
    os.sched_setaffinity(0, {args.cpu})
    os.environ.update(PASLANG_MAXPROCS="1", GOMAXPROCS="1")
    cases = [(role, ack) for role in ("candidate", "go", "rust") for ack in (False, True)]
    samples = {case: [] for case in cases}
    output = csv.writer(sys.stdout, lineterminator="\n")
    output.writerow(["round", "client", "ack", "ns"])
    for i in range(-6, args.rounds):
        for role, ack in cases:
            elapsed = measure(args.directory / role / "attach", ack, args.client_cpu)
            if i >= 0:
                samples[role, ack].append(elapsed)
                output.writerow([i + 1, role, int(ack), elapsed])
        cases = cases[1:] + cases[:1]
    for case, values in samples.items():
        print(case, statistics.quantiles(values, method="inclusive"), file=sys.stderr)


if __name__ == "__main__":
    main()
