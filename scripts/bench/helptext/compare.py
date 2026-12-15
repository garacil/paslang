# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Time a fresh process writing the result of a small command to a pipe. Durations are ns."""
import argparse
import csv
import gettext
from itertools import permutations
import os
from pathlib import Path
import statistics
import subprocess
import sys
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="directory with pas, go and rust")
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--compiler", default="paslangc")
    source.add_argument("--notice", type=Path, help="emit this UTF-8 notice instead of the short help")
    source.add_argument("--seeds", nargs=2, type=Path, help="compare two copies of a seed archive")
    source.add_argument("--info", type=Path, help="extract the directory entry of this Info file")
    source.add_argument("--catalog", type=Path, help="directory with es/LC_MESSAGES/paslang.mo for the gettext benchmark")
    parser.add_argument("--cpu", type=int, required=True)
    parser.add_argument("--rounds", type=int, default=300)
    args = parser.parse_args()
    if args.cpu not in os.sched_getaffinity(0) or args.rounds < 6 or args.rounds % 6:
        parser.error("select an available CPU and a positive multiple of six rounds")
    os.sched_setaffinity(0, {args.cpu})
    env = dict(os.environ, GOMAXPROCS="1", PASLANG_MAXPROCS="1", LC_ALL="C")
    if args.seeds is not None:
        a, b = args.seeds
        if a.samefile(b) or not a.stat().st_size or a.read_bytes() != b.read_bytes():
            parser.error("select two distinct files containing identical seed bytes")
        payload = b"equal\n"
    elif args.info is not None:
        argument = args.info.resolve()
        _, _, tail = argument.read_bytes().partition(b"START-INFO-DIR-ENTRY\n")
        payload, ending, _ = tail.partition(b"END-INFO-DIR-ENTRY\n")
        if not ending or not payload.startswith(b"* paslang: (paslang).") or payload.count(b"\n") != 1:
            parser.error("expected a single paslang directory entry")
    elif args.catalog is not None:
        env.update(LC_ALL="es", LANGUAGE="", PASLANG_LOCALEDIR=str(args.catalog.resolve()))
        argument = b"cannot assign to a constant"
        with (args.catalog / "es/LC_MESSAGES/paslang.mo").open("rb") as stream:
            translated = gettext.GNUTranslations(stream).gettext(argument.decode())
        if translated.encode() == argument:
            parser.error("missing Spanish translation")
        payload = translated.encode() + b"\n"
    elif args.notice is not None:
        payload = args.notice.read_bytes()
        payload.decode("utf-8")
        if not payload or b"\0" in payload:
            parser.error("select a nonempty notice without NUL bytes")
    else:
        payload = subprocess.check_output([args.compiler, "-h"], env=env)
        if b'Report bugs to:' not in payload or not payload.endswith(b'\n'):
            raise ValueError("use a compiler with the support address in its short help")
    if args.seeds is not None:
        arguments = [p.resolve() for p in args.seeds]
    elif args.catalog is not None or args.info is not None:
        arguments = [argument]
    else:
        arguments = [payload]
    commands = {name: [args.directory.resolve() / name, *arguments]
                for name in ("pas", "go", "rust")}
    orders = list(permutations(commands))
    samples = []
    writer = csv.DictWriter(sys.stdout, fieldnames=list(commands), lineterminator="\n")
    writer.writeheader()
    for i in range(-6, args.rounds):
        row = {}
        for name in orders[i % len(orders)]:
            start = time.perf_counter_ns()
            result = subprocess.run(commands[name], capture_output=True, env=env, check=True)
            row[name] = time.perf_counter_ns() - start
            if result.stdout != payload or result.stderr:
                raise ValueError(f"{name} produced unexpected output")
        if i >= 0:
            samples.append(row)
            writer.writerow(row)
    print(len(payload), "bytes per invocation", file=sys.stderr)
    for name in commands:
        times = [s[name] / 1000 for s in samples]
        q = statistics.quantiles(times, method="inclusive")
        print(name, "Q1, median, Q3 (us)", *q, file=sys.stderr)


if __name__ == "__main__":
    main()
