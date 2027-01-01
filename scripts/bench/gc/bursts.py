#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build and time identical waves of short-lived tasks on four physical cores."""

import argparse
import csv
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import resource
import shutil
from statistics import median
import subprocess
import time

HERE = Path(__file__).resolve().parent
JOBS, BATCH, ITEMS = 128 * 4, 1024, 128 * 4 * 8 * 1024
EXPECTED = ITEMS * (4 * (ITEMS - 1) + 14 + JOBS - 1 + BATCH - 1) // 2


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(args, env):
    compilers = {
        "previous": (args.previous, "-v"),
        "paslang": (args.candidate, "-v"),
        "c": ("gcc", "--version"),
        "rust": ("rustc", "-Vv"),
        "go-native": ("go", "version"),
    }
    for control in args.controls:
        name, _, path = control.partition("=")
        if not path or name in compilers:
            raise SystemExit(f"expected NAME=COMPILER with a new name, got {control}")
        compilers[name] = (path, "-v")
    programs = {}
    meta = {}
    for name, (driver, option) in compilers.items():
        path = shutil.which(driver)
        if not path:
            raise SystemExit(f"cannot find {driver}")
        out = args.directory / name
        if name == "c":
            ext, flags = "c", ["-O3", "-march=native", "-pthread"]
        elif name == "rust":
            ext, flags = "rs", ["-O", "-C", "target-cpu=native", "--edition", "2021"]
        elif name == "go-native":
            ext, flags = "go", ["build", "-trimpath"]
        else:
            ext, flags = "paslang", ["-cpu", "native", "-tune", "native"]
        source = HERE / ("bursts." + ext)
        command = [path, *flags, "-o", str(out), str(source)]
        subprocess.run(command, env=env, cwd=args.directory, check=True)
        programs[name] = out
        meta[name] = dict(version=subprocess.check_output([path, option], env=env, text=True),
                          build=command, source_sha256=sha(source), sha256=sha(out))
    return programs, meta


def sample(binary, managed, env):
    # No other child runs between these two snapshots.
    before = resource.getrusage(resource.RUSAGE_CHILDREN)
    start = time.monotonic_ns()
    run = subprocess.run([binary], env=env, capture_output=True, check=True, timeout=60)
    elapsed = time.monotonic_ns() - start
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    usage = (round((after.ru_utime - before.ru_utime) * 1e6),
             round((after.ru_stime - before.ru_stime) * 1e6),
             after.ru_nvcsw - before.ru_nvcsw, after.ru_nivcsw - before.ru_nivcsw)
    values = run.stdout.split()
    if run.stderr or len(values) != (5 if managed else 1) or not all(v.isdigit() for v in values):
        raise SystemExit(f"{binary} unexpected output {run.stdout!r} {run.stderr!r}")
    total, *gc = map(int, values)
    if total != EXPECTED:
        raise SystemExit(f"{binary} got {total}, expected {EXPECTED}")
    if managed:
        count, p95, p99, peak = gc
        if not (0 < count <= 256 and 0 < p95 <= p99 <= peak):
            raise SystemExit(f"{binary} invalid or truncated GC history {gc}")
    return elapsed, total, *(gc or [""] * 4), *usage


def balanced_orders(names):
    """Balance positions and immediate predecessors even across rounds."""
    n = len(names)
    if n < 3 or n % 2 == 0:
        raise ValueError("the design requires an odd number of programs")
    offsets = [0]
    for step in range(1, n // 2 + 1):
        offsets.extend((step, -step))
    # Two Williams squares. Within each, rotate by the final offset so
    # every round starts with the previous round's last program. These
    # boundaries supply exactly the missing self-pairs. The offset and
    # its double are both coprime to odd n. Each square returns to 0.
    orders = []
    for stride in (1, 2):
        rows = [[names[(stride * (j * offsets[-1] + i)) % n] for i in offsets]
                for j in range(n)]
        orders.extend(rows)
        orders.extend(row[::-1] for row in reversed(rows))
    return orders


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--previous", required=True, help="published paslangc")
    parser.add_argument("--candidate", default="paslangc")
    parser.add_argument("--go-level", required=True, choices=["v1", "v2", "v3", "v4"])
    parser.add_argument("--controls", nargs="+", default=[], metavar="NAME=COMPILER",
                        help="also compile with these earlier paslangc binaries, an even number of them")
    parser.add_argument("--blocks", type=int, default=1, help="number of balanced A/B pairs")
    args = parser.parse_args()
    if args.blocks < 1:
        parser.error("--blocks must be positive")
    if len(args.controls) % 2:
        parser.error("--controls takes an even number of compilers")
    args.directory = args.directory.resolve()
    cpus = sorted(os.sched_getaffinity(0))
    cores = {(Path(f"/sys/devices/system/cpu/cpu{c}/topology/thread_siblings_list")).read_text()
             for c in cpus}
    if len(cpus) != 4 or len(cores) != 4:
        parser.error("use taskset to select four CPUs on four different physical cores")
    args.directory.mkdir(parents=True, exist_ok=False)
    env = {k: v for k, v in os.environ.items() if not k.startswith(("PASLANG_", "GO"))}
    settings = dict(GOMAXPROCS="4", PASLANG_MAXPROCS="4", GOAMD64=args.go_level,
                    GOENV="off", GOWORK="off", GOTOOLCHAIN="local")
    env.update(settings)
    programs, meta = build(args, env)
    cpu = next(s.split(":", 1)[1].strip() for s in Path("/proc/cpuinfo").read_text().splitlines()
               if s.startswith("model name"))
    report = dict(utc=datetime.now(timezone.utc).isoformat(), cpu=cpu, kernel=platform.release(),
                  affinity=cpus, settings=settings, items=ITEMS, expected=EXPECTED, builds=meta,
                  blocks=args.blocks)
    (args.directory / "run.json").write_text(json.dumps(report, indent=2) + "\n")
    names = list(programs)
    orders = balanced_orders(names)
    with (args.directory / "samples.csv").open("x", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["series", "round", "position", "program", "elapsed_ns", "checksum",
                         "cycles", "p95_ns", "p99_ns", "max_ns", "user_us", "system_us",
                         "voluntary", "involuntary", "block"])
        pair = [("A", orders), ("B", [row[::-1] for row in orders[::-1]])]
        for index, (series, rows) in enumerate(pair * args.blocks):
            block = index // 2 + 1
            stats = {name: [] for name in names}
            for number, order in enumerate(rows, 1):
                for position, name in enumerate(order, 1):
                    values = sample(programs[name], name not in ("rust", "c"), env)
                    writer.writerow([series, number, position, name, *values, block])
                    stats[name].append(values)
            stream.flush()
            for name, launches in stats.items():
                ns = median(r[0] for r in launches)
                tails = [median(r[i] for r in launches) / 1000 for i in (3, 4)] if launches[0][2] else []
                print(block, series, name, f"{ns/1e6:.3f} ms  {ITEMS*1000/ns:.2f} M items/s",
                      f"GC p95/p99 {tails[0]:.1f}/{tails[1]:.1f} us" if tails else "GC n/a")


if __name__ == "__main__":
    main()
