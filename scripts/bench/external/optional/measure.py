# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rotate four native clients. Report raw rounds for independent checks."""
import csv
import subprocess
import sys

clients = ['paslang', 'required', 'rust', 'go']
rows = csv.writer(sys.stdout)
rows.writerow(['size', 'round', 'client', 'count', 'nanoseconds'])
for size, expected, args in [(65536, 32768, []), (16, 1000000, ['short'])]:
    for sample in range(-1, 16):
        order = clients[sample % 4:] + clients[:sample % 4]
        for client in order:
            count, ns = map(int, subprocess.check_output(
                ['./' + client + '-amd64', *args], timeout=30).split())
            if count != expected or ns <= 0:
                raise RuntimeError((size, client, count, ns))
            if sample >= 0:
                rows.writerow([size, sample, client, count, ns])
