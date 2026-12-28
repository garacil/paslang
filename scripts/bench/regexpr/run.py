#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Interleave all 24 orders. Check every answer before keeping a time."""
from pathlib import Path
import argparse
import csv
import hashlib
import itertools
import os
import random
import re
import resource
import subprocess

PATTERNS = dict(literal='permission denied', classes='status=[45][0-9]{2}',
                alternation='ERROR|WARN|FATAL',
                captures=r'^([A-Z][a-z]{2}) (\d{2}) (\d{2}:\d{2}:\d{2}) ')
NAMES = ('paslang', 'c', 'rust', 'go')


def records():
    rng = random.Random(664)
    for i in range(2048):
        level = rng.choice('INFO INFO DEBUG NOTICE WARN ERROR FATAL'.split())
        status = rng.choice([200, 201, 202, 301, 304, 400, 403, 404, 502])
        path = rng.choice(['/', '/account', '/api/v1/session', '/search', '/docs/manual'])
        message = rng.choice(['permission denied', 'accepted', 'timeout', 'request complete'])
        yield (f'Dec 28 10:{i//60:02}:{i%60:02} api-{i%23} portal[{1000+i%97}]: '
               f'{level} GET {path} status={status} {message}')


def cpu():
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    return round(1e6 * (usage.ru_utime + usage.ru_stime))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--passes', type=int, default=1024)
    parser.add_argument('--blocks', type=int, default=1)
    args = parser.parse_args()
    if min(args.passes, args.blocks) < 1 or len(os.sched_getaffinity(0)) != 1:
        parser.error('select one CPU and positive counts')
    env = dict(os.environ, GOMAXPROCS='1', PASLANG_MAXPROCS='1')
    orders = list(itertools.permutations(NAMES))
    random.Random(664).shuffle(orders)
    lines = list(records())
    with args.output.open('x') as out:
        writer = csv.writer(out, lineterminator='\n')
        writer.writerow('case round position language searches checksum sha256 ns wall_ns cpu_us peak_kib minor major'.split())
        for case, pat in PATTERNS.items():
            capture = case == 'captures'
            payload = ('\n'.join([pat, str(args.passes), str(int(capture)), *lines])+'\n').encode()
            if capture:
                spans = [v for s in lines for k in range(1, 4) for v in re.search(pat, s).span(k)]
                answers = ''.join(f'{v},' for v in spans).encode()
                hits = sum(spans) * args.passes
            else:
                answers = ''.join(str(int(bool(re.search(pat, s)))) for s in lines).encode()
                hits = answers.count(b'1') * args.passes
            digest = hashlib.sha256(answers).hexdigest()
            for i, order in enumerate(orders * args.blocks, 1):
                for j, lang in enumerate(order, 1):
                    before = cpu()
                    run = subprocess.run([args.directory/'launch', args.directory/(lang+'-native')],
                                         input=payload, env=env, capture_output=True, timeout=180, check=True)
                    used = cpu() - before
                    got, checksum, ns = run.stdout.splitlines()
                    if got != answers or int(checksum) != hits or int(ns) <= 0:
                        raise ValueError(f'wrong output in {case} from {lang}')
                    wall, minor, major, peak = map(int, run.stderr.split())
                    writer.writerow([case, i, j, lang, 2048*args.passes, hits, digest,
                                     int(ns), wall, used, peak, minor, major])
                    out.flush()


if __name__ == '__main__':
    main()
