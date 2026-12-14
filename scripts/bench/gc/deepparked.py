# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
"""Run comparison programs in turn and give the medians.

usage: deepparked.py rounds name=binary ... -- arguments
Each binary prints lines of a name and an integer (checksum, cycles,
paused_ns, elapsed_ns, and for deepparked pause_max_ns and
worst_batch_ns); the checksums must agree. The rounds are interleaved
(one run of each binary a round) and the first round is a warm-up that
is not counted. PASLANG_MAXPROCS and GOMAXPROCS (16 unless given) do
not limit Rust's threads: for fewer processors run this under taskset.
"""
import os
import statistics
import subprocess
import sys

rounds = int(sys.argv[1])
cut = sys.argv.index('--')
programs = [a.split('=', 1) for a in sys.argv[2:cut]]
args = sys.argv[cut + 1:]
env = dict(os.environ)
env.setdefault('PASLANG_MAXPROCS', '16')
env.setdefault('GOMAXPROCS', env['PASLANG_MAXPROCS'])
COLUMNS = (('elapsed_ns', 'Timed part (ms)'), ('worst_batch_ns', 'Longest batch of 256 (ms)'),
           ('cycles', 'Collections'), ('paused_ns', 'Stopped (ms)'), ('pause_max_ns', 'Most by one collection (ms)'))
got = {name: {} for name, _ in programs}
sums = set()
for r in range(rounds + 1):
    for name, binary in programs:
        out = subprocess.run([binary] + args, env=env, capture_output=True, text=True, timeout=900)
        if out.returncode != 0:
            sys.exit(f'{name}: exit {out.returncode}: {out.stderr[-300:]}')
        fields = dict(line.split() for line in out.stdout.splitlines())
        sums.add(fields['checksum'])
        if int(fields.get('missed', 0)):
            sys.exit(f'{name}: {fields["missed"]} collections not seen: their stops are unknown')
        if r:
            for k, v in fields.items():
                if k != 'checksum':
                    got[name].setdefault(k, []).append(int(v))
if len(sums) != 1:
    sys.exit(f'checksums differ: {sorted(sums)}')
shown = [(k, title) for k, title in COLUMNS if all(k in got[name] for name, _ in programs)]
print(f'{rounds} rounds of "{" ".join(args)}", PASLANG_MAXPROCS={env["PASLANG_MAXPROCS"]} '
      f'GOMAXPROCS={env["GOMAXPROCS"]}; checksum {sums.pop()}; medians (and the worst round)')
print('| Implementation | ' + ' | '.join(title for _, title in shown) + ' |')
print('|---|' + '---:|' * len(shown))
for name, _ in programs:
    cells = []
    for k, _ in shown:
        v = got[name][k]
        if k == 'cycles':
            cells.append(f'{statistics.median(v):.0f}')
        else:
            cells.append(f'{statistics.median(v) / 1e6:.3f} ({max(v) / 1e6:.3f})')
    print(f'| {name} | ' + ' | '.join(cells) + ' |')
