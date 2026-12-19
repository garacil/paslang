#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare the four JSON writers in the current directory on an idle Linux host."""
import argparse
import json
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import sys

PEAK = Path(__file__).resolve().parents[1] / "peak.py"
BUDGET = {"go": 0.99, "rust": 0.99, "manual": 1.10}
ROLES = ("paslang", *BUDGET)
KEYS = "caller callee channel codec session number domain account source language provider endpoint".split()
VALUES = [
    "+34965123456", "+34123456789", "PJSIP/desk-0001", "PCMA/8000",
    "ivr-eu-20261219", "0012323400012345", "pbx.example.org", 'ACME "north"',
    "sip:101@host", "es-ES, en-US", "gateway-02", "user-terminalaaa",
]


def oracle(shape, shift):
    pairs = list(zip(KEYS, VALUES[shift:] + VALUES[:shift]))
    obj = dict(pairs) if shape == "flat" else dict(source=dict(pairs[:6]), target=dict(pairs[6:]))
    return (json.dumps(obj, separators=(",", ":")) + "\n").encode()


def run(profile, shape, options):
    lines = [oracle(shape, i) for i in range(12)]
    assert all(len(s) == (312 if shape == "flat" else 334) for s in lines)
    data = [x for pair in zip(KEYS, VALUES) for x in pair]
    prefix = [options.qemu, "-L", options.sysroot] if options.qemu else []
    count = options.objects
    checksum = sum(len(lines[r % 12]) + lines[r % 12][r & 255] for r in range(count))

    def sample(role, size, rss=False):
        cmd = prefix + ["./" + role + "-" + profile, str(size), shape, *data]
        if rss:
            cmd = [sys.executable, "-IB", str(PEAK)] + cmd
        proc = subprocess.run(cmd, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=120)
        output = proc.stdout.splitlines(keepends=True)
        total, ns = map(int, output[-1].split())
        if size == 12:
            if output[:-1] != lines:
                raise ValueError(f"{role} {profile} {shape} output mismatch")
        elif len(output) != 1 or total != checksum:
            raise ValueError(f"{role} {profile} {shape} checksum {total}, expected {checksum}")
        if rss:
            return int(re.search(rb"peak (\d+) KiB, exit status 0", proc.stderr)[1])
        return ns / 1e6

    for role in ROLES:
        sample(role, 12)
        for pos, bad in [(2, data[0]), (1, b"\xff"), (0, "\ufdd0"), (1, "\U0001ffff")]:
            invalid = data.copy()
            invalid[pos] = bad
            cmd = prefix + ["./" + role + "-" + profile, "1", shape, *invalid]
            proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=15)
            if not 0 < proc.returncode < 128 or proc.stdout:
                raise ValueError(f"{role} {profile} {shape} invalid input {bad!r}: {proc!r}")
    print("verified", profile, shape, len(lines[0]), checksum, flush=True)
    ok = True
    for metric in ("ms", "KiB"):
        samples = {role: [] for role in ROLES}
        for r in range(options.rounds):
            # Each writer occupies every position once in four rounds.
            order = ROLES[r % len(ROLES):] + ROLES[:r % len(ROLES)]
            for role in order:
                samples[role].append(sample(role, count, metric == "KiB"))
            print(profile, shape, metric, r, *[samples[k][-1] for k in ROLES], flush=True)
        values = {k: median(v) for k, v in samples.items()}
        print("median", profile, shape, metric, values, flush=True)
        if not options.qemu:
            for role, limit in BUDGET.items():
                ratio = values["paslang"] / values[role]
                if ratio > limit:
                    print("over budget", profile, shape, metric, role, ratio, limit, flush=True)
                    ok = False
    return ok


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rounds", type=int, default=40)
    parser.add_argument("--objects", type=int, default=200000)
    parser.add_argument("--qemu", help="run ARM64 binaries under QEMU, report only")
    parser.add_argument("--sysroot", default="/usr/aarch64-linux-gnu")
    options = parser.parse_args()
    if options.objects <= 12 or options.rounds < 1:
        parser.error("need at least 13 objects and one round")
    os.environ.update(GOMAXPROCS="1", PASLANG_MAXPROCS="1")
    print("columns", *ROLES, "objects", options.objects, "rounds", options.rounds, flush=True)
    results = [run(profile, shape, options)
               for profile in (["arm"] if options.qemu else ["native", "base"])
               for shape in ("flat", "nested")]
    return 0 if all(results) else 1


if __name__ == "__main__":
    sys.exit(main())
