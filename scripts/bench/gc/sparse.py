# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
"""Compare anonymous resident memory at the same sparse-population cuts on GNU/Linux."""
import itertools
import json
import os
from pathlib import Path
import random
import select
import statistics
import subprocess
import sys

PER_WAVE = 32768
WAVES = 12
STRIDE = 64


def check_line(process, expected):
    if not select.select([process.stdout], [], [], 30)[0]:
        raise TimeoutError(f"{process.args[0]} timed out before {expected}")
    observed = process.stdout.readline().strip()
    if observed != expected:
        raise ValueError(f"{process.args[0]} printed {observed!r}, expected {expected!r}")


def measure(binary, checksums, retained):
    env = dict(os.environ, GOMAXPROCS="4", PASLANG_MAXPROCS="4")
    with subprocess.Popen([binary], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          text=True, env=env) as process:
        try:
            samples = []
            rollup = Path(f"/proc/{process.pid}/smaps_rollup")
            for wave, total in enumerate(checksums):
                check_line(process, f"{wave} {total}")
                rows = rollup.read_text().splitlines()
                value = next(row for row in rows if row.startswith("Pss_Anon:"))
                samples.append(int(value.split()[1]))
                process.stdin.write("\n")
                process.stdin.flush()
            check_line(process, f"sum {retained}")
            if process.wait(timeout=30):
                raise RuntimeError(f"{binary} exited {process.returncode}")
            return samples
        finally:
            if process.poll() is None:
                process.kill()


def main():
    binaries = [Path(arg).resolve() for arg in sys.argv[1:]]
    if not binaries or len(os.sched_getaffinity(0)) != 4:
        sys.exit("Run on four physical cores and pass the paths to the benchmark binaries.")
    sums = [sum(w * PER_WAVE + j + j % 11 for j in range(PER_WAVE)) for w in range(WAVES)]
    checksums = list(itertools.accumulate(sums, initial=0))
    retained = sum(w * PER_WAVE + j + j % 11 for w in range(WAVES)
                   for j in range(0, PER_WAVE, STRIDE))
    runs = {str(binary): [] for binary in binaries}
    rng = random.Random(709)
    for _ in range(5):
        rng.shuffle(binaries)
        for binary in binaries:
            runs[str(binary)].append(measure(binary, checksums, retained))
    for binary, samples in runs.items():
        delta = [max(row) - row[0] for row in samples]
        print(json.dumps({"binary": binary, "pss_anon_kib": samples,
                          "median_peak_above_start_kib": statistics.median(delta)}))


if __name__ == "__main__":
    main()
