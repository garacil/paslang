#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Measure four builds of the loopback service in all 24 orders."""
import argparse
import csv
import itertools
from pathlib import Path
import random
import statistics
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from servers import expected_output, settle  # noqa: E402


def counters():
    lines = Path("/proc/net/netstat").read_text().splitlines()
    for i, line in enumerate(lines):
        if line.startswith("TcpExt:"):
            fields = dict(zip(line.split(), lines[i + 1].split()))
            return [int(fields[k]) for k in ("ListenOverflows", "ListenDrops", "TCPSynRetrans")]
    raise RuntimeError("missing Linux TCP statistics")


def sample(folder, program, clients, server):
    settle()
    before = counters()
    child = subprocess.run([folder / "launch", folder / program, "-selftest", str(clients)],
                           capture_output=True, check=True, timeout=600)
    after = counters()
    expected = expected_output(server, clients)
    if child.stdout != expected.encode():
        raise ValueError((program, clients, child.stdout))
    ns, minor, major, peak = map(int, child.stderr.split())
    if ns <= 0 or peak <= 0:
        raise ValueError(child.stderr)
    return [ns, peak, minor, major, *(a - b for a, b in zip(after, before))]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path, help="directory with launch and the eight builds")
    parser.add_argument("csv", type=Path, help="new sample file")
    parser.add_argument("--server", choices=("apisrv", "httpd", "termd"), default="apisrv")
    args = parser.parse_args()
    programs = ("previous", "paslang", "go", "rust")
    orders = list(itertools.permutations(programs))
    seeds = {"apisrv": 444, "httpd": 880, "termd": 238}
    random.Random(seeds[args.server]).shuffle(orders)
    with args.csv.open("x", newline="") as output:
        writer = csv.writer(output, lineterminator="\n")
        writer.writerow(["profile", "clients", "round", "position", "program", "ns",
                         "peak_kib", "minor", "major", "overflows", "drops", "syn_retrans"])
        for profile in ("native", "base"):
            for clients in (2000, 10000):
                samples = {p: [] for p in programs}
                for number, order in enumerate(orders, 1):
                    for position, name in enumerate(order, 1):
                        row = sample(args.folder.resolve(), name + "-" + profile, clients, args.server)
                        samples[name].append(row)
                        writer.writerow([profile, clients, number, position, name, *row])
                        output.flush()
                for name, rows in samples.items():
                    print(profile, clients, name, *map(statistics.median, zip(*rows)), flush=True)


if __name__ == "__main__":
    main()
