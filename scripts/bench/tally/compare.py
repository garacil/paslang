# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build and time the same inclusive XOR with a global counter on GNU/Linux amd64."""
import argparse
import csv
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import statistics
import subprocess

HERE = Path(__file__).resolve().parent


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def first(*args):
    return subprocess.check_output(args, text=True).splitlines()[0]


def build(out, trees):
    commands = []
    binaries = {}

    def compile_one(cmd, name=None, **env):
        subprocess.run(cmd, check=True, cwd=out, env=dict(os.environ, **env))
        commands.append(dict(command=list(map(str, cmd)), env=env, source=sha(cmd[-1])))
        if name:
            binaries[name] = cmd[-2]

    for role, tree in trees.items():
        dest = out / role
        dest.mkdir()
        lib = tree / 'lib/paslang'
        if not lib.is_dir():
            lib = tree / 'build'
        cc = [tree / 'bin/paslangc', '-cpu', 'native', '-Fu', lib]
        compile_one([*cc, '-c', '-o', dest / 'tallyu', HERE / 'tallyu.paslang'],
                    PASLANG_LIB=str(lib))
        for case in ('tally', 'tally_local'):
            compile_one([*cc, '-Fu', dest, '-o', dest / case, HERE / (case + '.paslang')],
                        role + '_' + case, PASLANG_LIB=str(lib))
    compile_one(['go', 'build', '-o', out / 'go', HERE / 'tally.go'], 'go', GOAMD64='v3')
    compile_one(['rustc', '--edition=2021', '-O', '-C', 'target-cpu=native',
                 '-o', out / 'rust', HERE / 'tally.rs'], 'rust')
    return commands, binaries


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tree', type=Path, help='build tree or installed prefix')
    parser.add_argument('out', type=Path, help='new output directory')
    parser.add_argument('--parent', type=Path, help='previous build tree or installed prefix')
    parser.add_argument('--cpu', type=int, required=True)
    parser.add_argument('--rounds', type=int, default=12)
    args = parser.parse_args()
    if args.rounds < 2 or args.cpu not in os.sched_getaffinity(0):
        parser.error('select an available CPU and at least two rounds')
    out = args.out.resolve()
    out.mkdir(parents=True)
    trees = {}
    if args.parent:
        trees['parent'] = args.parent.resolve()
    trees['candidate'] = args.tree.resolve()
    versions = {name: first(tree / 'bin/paslangc', '-v') for name, tree in trees.items()}
    versions.update(go=first('go', 'version'), rust=first('rustc', '--version'))
    commands, binaries = build(out, trees)
    info = dict(cpu=args.cpu, model=first('grep', '-m1', 'model name', '/proc/cpuinfo'),
                clock=first('cat', '/sys/devices/system/clocksource/clocksource0/current_clocksource'),
                versions=versions, builds=commands, binaries={k: sha(p) for k, p in binaries.items()},
                start=datetime.now(timezone.utc).isoformat())
    print(versions, flush=True)
    names = list(binaries)
    rows = []
    for i in range(-1, args.rounds):
        row = {}
        start = i % len(names)
        for name in names[start:] + names[:start]:
            fields = subprocess.check_output(
                ['taskset', '-c', str(args.cpu), binaries[name]], timeout=120, text=True).split()
            if fields[:-1] != ['counter', '2000000000', 'x', '2000000000', 'ns'] or int(fields[-1]) <= 0:
                raise ValueError((name, fields))
            row[name] = int(fields[-1])
        if i >= 0:
            rows.append(row)
        else:
            info['warmup_ns'] = row
        print(i, row, flush=True)
    info['end'] = datetime.now(timezone.utc).isoformat()
    with (out / 'samples.csv').open('w', newline='') as stream:
        writer = csv.DictWriter(stream, fieldnames=names, lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)
    info['quartiles_ms'] = {}
    for name in names:
        quartiles = statistics.quantiles([r[name] / 1e6 for r in rows], method='inclusive')
        info['quartiles_ms'][name] = quartiles
        print(name, 'ms (Q1, median, Q3)', *quartiles)
    (out / 'receipt.json').write_text(json.dumps(info, indent=2) + '\n')


if __name__ == '__main__':
    main()
