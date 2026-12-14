# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Measure integer reductions on GNU/Linux amd64. Keep the samples and executables."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import statistics
import subprocess

HERE = Path(__file__).resolve().parent
EXPECTED = {
    "xor": ["x", "2000000001", "ns"],
    "batch": ["11038", "983102371"],
    "sums": ["217799070229924126"],
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(out, case, role, trees):
    exe = out / role / case
    exe.parent.mkdir(exist_ok=True)
    env = os.environ.copy()
    folder = HERE.parent / "plainfor" if case == "xor" else HERE
    if role == "go":
        source = folder / (case + ".go")
        env["GOAMD64"] = "v3"
        cmd = ["go", "build", "-o", exe, source]
    elif role == "rust":
        source = folder / (case + ".rs")
        cmd = ["rustc", "--edition=2021", "-O", "-C", "target-cpu=native", "-o", exe, source]
    else:
        source = folder / (case + ".paslang")
        root = trees[role]
        lib = root / "lib/paslang"
        if not lib.is_dir():
            lib = root / "build"
        env["PASLANG_LIB"] = str(lib)
        cmd = [root / "bin/paslangc", "-cpu", "native", "-Fu", lib, "-o", exe, source]
    subprocess.run(cmd, check=True, env=env, cwd=out)
    return dict(case=case, role=role, src=sha(source), cmd=list(map(str, cmd)), sha256=sha(exe))


def first(*args):
    return subprocess.check_output(args, text=True).splitlines()[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tree", type=Path, help="paslang build tree or installed prefix")
    parser.add_argument("out", type=Path, help="fresh directory for binaries and receipt.json")
    parser.add_argument("--parent", type=Path, help="optional previous build tree or prefix")
    parser.add_argument("--cpu", type=int, required=True, help="logical CPU for taskset")
    parser.add_argument("--rounds", type=int, default=20)
    args = parser.parse_args()
    if args.rounds < 2 or args.cpu not in os.sched_getaffinity(0):
        parser.error("select an available CPU and at least two rounds")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if (out / "receipt.json").exists():
        parser.error("choose a fresh output directory")
    trees = {}
    if args.parent:
        trees["parent"] = args.parent.resolve()
    trees["candidate"] = args.tree.resolve()
    versions = {name: first(root / "bin/paslangc", "-v") for name, root in trees.items()}
    versions.update(go=first("go", "version"), rust=first("rustc", "--version"))
    print(versions, flush=True)
    roles = [*trees, "go", "rust"]
    builds = [build(out, case, role, trees) for case in EXPECTED for role in roles]
    builds.append(build(out, "formula", "rust", trees))
    runs = []
    info = dict(cpu=args.cpu, model=first("grep", "-m1", "model name", "/proc/cpuinfo"),
                clock=first("cat", "/sys/devices/system/clocksource/clocksource0/current_clocksource"),
                versions=versions, GOAMD64="v3", builds=builds, runs=runs, summary_ms={},
                start=datetime.now(timezone.utc).isoformat())
    for i in range(-1, args.rounds):
        for case in list(EXPECTED)[::1 if i % 2 else -1]:
            group = [(role, case) for role in roles]
            if case == "batch":
                group.append(("rust", "formula"))
            k = i % len(group)
            for role, name in group[k:] + group[:k]:
                fields = subprocess.check_output(
                    ["taskset", "-c", str(args.cpu), out / role / name], text=True
                ).split()
                if fields[:-1] != EXPECTED[case] or int(fields[-1]) <= 0:
                    raise ValueError((role, name, fields))
                runs.append(dict(round=i, case=name, role=role, ns=int(fields[-1])))
    info["end"] = datetime.now(timezone.utc).isoformat()
    for item in builds:
        case, role = item["case"], item["role"]
        ms = [r["ns"] / 1e6 for r in runs
              if r["round"] >= 0 and r["case"] == case and r["role"] == role]
        quartiles = statistics.quantiles(ms, method="inclusive")
        info["summary_ms"][case + "-" + role] = quartiles
        print(case, role, "ms (Q1, median, Q3)", *quartiles)
    (out / "receipt.json").write_text(json.dumps(info, indent=2) + "\n")


if __name__ == "__main__":
    main()
