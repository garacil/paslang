#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""An integer store through a pointer is one machine store (P698).

In the assembly paslangc wrote for testdata/gcrawstore.paslang, the
routine plainwords names nothing of the collector's unit: no call of
p_f.7_pasheap..., on amd64 or on arm64 (--arm), and it holds the four
kinds of store it is written with. Nor does plainblocks, whose Move and
FillChar write bytes. The routines viewword and numberword, which store
a managed pointer through an integer view, each call pasheap's
PasGcInteger, the tracked store; managedblocks, whose Move and FillChar
write a record that holds a pointer, calls GcProbeMove twice and
PasGcFill once.
"""

import re
import sys


def routines(lines):
    """The lines of each routine of the program, by its name."""
    found, name = {}, ""
    for line in lines:
        m = re.match(r"^(p_[A-Za-z0-9_.]+|rt_[A-Za-z0-9_]+|pas_main):$", line)
        if m:
            name = m.group(1)
            found[name] = []
            continue
        if name:
            found[name].append(line.strip())
    return found


def one(found, suffix, path):
    names = [n for n in found if re.match(r"^p_f[.]0_[0-9]+_" + suffix + "$", n)]
    if len(names) != 1:
        raise SystemExit(f"check_rawstore: {len(names)} routines named {suffix} in {path}")
    return found[names[0]]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    arm = "--arm" in sys.argv[1:]
    if len(args) != 1:
        raise SystemExit("usage: check_rawstore.py file.s [--arm]")
    path = args[0]
    found = routines(open(path).read().splitlines())
    plain = one(found, "plainwords", path)
    tracked = [line for line in plain if "pasheap" in line]
    if tracked:
        print("\n".join(tracked[:10]))
        raise SystemExit(f"check_rawstore: plainwords reaches the collector {len(tracked)} times in {path}")
    if arm:
        stores = [line for line in plain if re.match(r"^(str|strb|strh|stur|sturb|sturh) ", line)]
    else:
        stores = [line for line in plain if re.match(r"^mov[bwlq] %\w+, -?\d*\(%\w+", line)]
    if len(stores) < 4:
        raise SystemExit(f"check_rawstore: only {len(stores)} stores in plainwords in {path}")
    blocks = [line for line in one(found, "plainblocks", path) if "pasheap" in line]
    if blocks:
        print("\n".join(blocks[:10]))
        raise SystemExit(f"check_rawstore: plainblocks reaches the collector {len(blocks)} times in {path}")
    managed = one(found, "managedblocks", path)
    moves = sum("pasheap11_gcprobemove" in line for line in managed)
    fills = sum("pasheap9_pasgcfill" in line for line in managed)
    if moves != 2 or fills != 1:
        raise SystemExit(f"check_rawstore: managedblocks tracks {moves} moves and {fills} fills, "
                         f"not 2 and 1, in {path}")
    for name in ("viewword", "numberword"):
        body = one(found, name, path)
        if not any("pasgcinteger" in line for line in body):
            raise SystemExit(f"check_rawstore: {name} does not track its store in {path}")
    print(f"check_rawstore: plainwords stores {len(stores)} times and plainblocks copies with no call, "
          f"the two views and the three managed blocks are tracked in {path}")


if __name__ == "__main__":
    main()
