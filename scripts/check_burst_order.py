# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the launch order without building or running any benchmark."""
from collections import Counter
from pathlib import Path
import runpy

orders = runpy.run_path(str(Path(__file__).parent / "bench/gc/bursts.py"))["balanced_orders"]
for n in (5, 7, 9):
    programs = list(range(n))
    rows = orders(programs)
    if len(rows) != 4 * n or any(sorted(row) != programs for row in rows):
        raise SystemExit(f"invalid rounds for {n} programs")
    for position in zip(*rows):
        if Counter(position) != Counter({p: 4 for p in programs}):
            raise SystemExit(f"unbalanced launch positions for {n} programs")
    # Include transitions between rounds, series, and successive blocks.
    sequence = [p for row in rows for p in row]
    block = sequence + sequence[::-1]
    pairs = Counter(zip(block, block[1:] + block[:1]))
    for a in programs:
        for b in programs:
            if pairs[a, b] != 8:
                raise SystemExit(f"expected 8 transitions from {a} to {b}, got {pairs[a, b]}")
    print(f"ok balanced launch order for {n} programs")
