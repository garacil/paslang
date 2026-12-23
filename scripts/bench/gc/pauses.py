#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compare completed-cycle pauses against the same optimized Go executable."""

import argparse
from itertools import permutations
import json
import os
from pathlib import Path
from statistics import median
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
CASES = {"trees": 68332206, "heap": 33554368}
# P260. Both the mean and the maximum must beat Go on each workload.
# A ratio of medians alone could conceal a loss in most paired rounds.
BUDGET = 0.99


def build(args, env):
    out = args.directory
    out.mkdir(parents=True, exist_ok=True)
    programs = {}
    for cpu in args.cpu:
        path = out / ("paslang-" + cpu)
        tune = ["-tune", "native"] if cpu == "native" else []
        subprocess.run(["paslangc", "-cpu", cpu, *tune, "-Fu", args.units,
                        "-o", path, HERE / "pauses.paslang"], check=True)
        programs[cpu] = path
    programs["go"] = out / "go"
    subprocess.run(["go", "build", "-trimpath", "-o", programs["go"], HERE / "pauses.go"],
                   env=dict(env, GOAMD64=args.go_native_level, GOENV="off", GOWORK="off",
                            GOTOOLCHAIN="local"), check=True)
    if args.rust:
        programs["rust"] = out / "rust"
        subprocess.run(["rustc", "-O", "-C", "target-cpu=native", "--edition", "2021",
                        "-o", programs["rust"], HERE / "pauses.rs"], check=True)
    return programs


def read_sample(case, language, output):
    fields = output.split()
    if len(fields) != (1 if language == "rust" else 7) or not all(v.isdecimal() for v in fields):
        raise ValueError(f"{language} {case} malformed result {output!r}")
    checksum, *stats = map(int, fields)
    if checksum != CASES[case]:
        raise ValueError(f"{language} {case} checksum {checksum}")
    if language == "rust":
        return {"checksum": checksum}
    cycles, total, peak, p50, p95, p99 = stats
    if not (0 < cycles <= 256 and 0 < p50 <= p95 <= p99 <= peak <= total <= cycles * peak):
        raise ValueError(f"{language} {case} invalid pause history {stats}")
    return dict(checksum=checksum, cycles=cycles, total_ns=total, max_ns=peak,
                mean_ns=total / cycles, p50_ns=p50, p95_ns=p95, p99_ns=p99)


def compare(rounds):
    result = {}
    for key in ("mean_ns", "max_ns"):
        pairs = [(r["paslang"][key], r["go"][key]) for r in rounds]
        pl, go = (median(values) for values in zip(*pairs))
        ratio = median(p / g for p, g in pairs)
        result[key] = dict(paslang=pl, go=go, paired_ratio=ratio,
                           passed=ratio <= BUDGET and pl <= BUDGET * go)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--units", type=Path, default=Path("build"))
    parser.add_argument("--cpu", default="native,base")
    parser.add_argument("--go-native-level", choices=("v1", "v2", "v3", "v4"), required=True)
    parser.add_argument("--rust", action="store_true", help="include elapsed time for the Box twin")
    parser.add_argument("-n", type=int, help="rounds, a multiple of the number of execution orders")
    args = parser.parse_args()
    args.cpu = args.cpu.split(",")
    if len(set(args.cpu)) != len(args.cpu) or set(args.cpu) - {"base", "native"}:
        parser.error("select native, base or both")
    cpus = sorted(os.sched_getaffinity(0))
    if len(cpus) < 2:
        parser.error("concurrent GC requires at least two CPUs")
    orders = list(permutations(("paslang", "go", "rust") if args.rust else ("paslang", "go")))
    count = args.n if args.n is not None else (12 if args.rust else 8)
    if count < 1 or count % len(orders):
        parser.error(f"round count must be a positive multiple of {len(orders)}")
    env = {k: v for k, v in os.environ.items()
           if not k.startswith("PASLANG_") and k not in ("GOGC", "GOMEMLIMIT", "GODEBUG", "GOFLAGS")}
    env.update(PASLANG_MAXPROCS=str(len(cpus)), GOMAXPROCS=str(len(cpus)))
    programs = build(args, env)
    report = dict(affinity=cpus, go_native_level=args.go_native_level, budget=BUDGET, results=[])
    passed = True
    for cpu in args.cpu:
        for case in CASES:
            rounds = []
            for trial in range(count):
                row = {}
                for lang in orders[trial % len(orders)]:
                    path = programs[cpu if lang == "paslang" else lang]
                    start = time.perf_counter_ns()
                    run = subprocess.run([path, case], check=True, env=env, timeout=120,
                                         capture_output=True, text=True)
                    elapsed = time.perf_counter_ns() - start
                    if run.stderr:
                        raise ValueError(f"{path} emitted {run.stderr!r}")
                    row[lang] = dict(elapsed_ns=elapsed, **read_sample(case, lang, run.stdout))
                rounds.append(row)
            verdict = compare(rounds)
            report["results"].append(dict(cpu=cpu, case=case, rounds=rounds, verdict=verdict))
            for key, result in verdict.items():
                print(cpu, case, key, result, flush=True)
                passed &= result["passed"]
    (args.directory / "pauses.json").write_text(json.dumps(report, indent=2) + "\n")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
