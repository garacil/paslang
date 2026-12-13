# This file is part of paslang's benchmarks.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# GPL version 3 or later. See COPYING.

"""Compare the object replacement and parked-routine workloads on GNU/Linux."""
import argparse
import json
import os
from pathlib import Path
import re
from statistics import median
import subprocess


def samples(binary):
    run = subprocess.run(
        [binary], check=True, capture_output=True, text=True, timeout=120,
        env={**os.environ, "GOMAXPROCS": "4", "PASLANG_MAXPROCS": "4"},
    )
    return run.stdout.splitlines()


def replacements(binary, collector):
    lines = samples(binary)
    if not lines or lines.pop(0) != "checksum 9654973596576":
        raise ValueError(f"{binary}: wrong final checksum")
    if collector:
        for metric in ("cycles", "paused_ns"):
            if not lines or not re.fullmatch(rf"{metric} [1-9][0-9]*", lines.pop(0)):
                raise ValueError(f"{binary}: missing positive {metric}")
    times = [int(line) for line in lines]
    if len(times) != 256 or min(times) <= 0:
        raise ValueError(f"{binary}: expected 256 positive batch times")
    return sum(times) / 1e6


def pauses(binary):
    lines = samples(binary)
    if len(lines) != 7:
        raise ValueError(f"{binary}: expected seven completed cycles")
    values = []
    for line in lines:
        match = re.fullmatch(r"100000 parked: pause_ns=([1-9][0-9]*) gc_call_ns=([1-9][0-9]*)", line)
        if not match:
            raise ValueError(f"{binary}: invalid cycle measurement: {line}")
        values.append(int(match[1]) / 1e6)
    return values


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bin_dir", type=Path, help="directory containing the five benchmark binaries")
    args = parser.parse_args()
    folder = args.bin_dir.resolve()
    cpus = sorted(os.sched_getaffinity(0))
    cores = set()
    for cpu in cpus:
        topology = Path(f"/sys/devices/system/cpu/cpu{cpu}/topology")
        cores.add(tuple((topology / name).read_text().strip()
                        for name in ("physical_package_id", "core_id")))
    if len(cpus) != 4 or len(cores) != 4:
        parser.error("use taskset to select one hardware thread on each of four physical cores")

    languages = ["paslang", "go", "rust"]
    totals = {name: [] for name in languages}
    for trial in range(9):
        offset = trial % len(languages)
        for name in languages[offset:] + languages[:offset]:
            elapsed = replacements(folder / f"nodes-{name}", name != "rust")
            if trial:
                totals[name].append(elapsed)

    parked = {"paslang": [], "go": []}
    for trial in range(3):
        order = list(parked) if trial % 2 == 0 else list(reversed(parked))
        for name in order:
            parked[name].extend(pauses(folder / f"parked-{name}"))
    print(json.dumps({
        "logical_cpus": cpus,
        "replacement_median_ms": {name: median(values) for name, values in totals.items()},
        "parked_pause_median_ms": {name: median(values) for name, values in parked.items()},
    }, indent=2))


if __name__ == "__main__":
    main()
