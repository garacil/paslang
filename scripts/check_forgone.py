#!/usr/bin/env python3
"""A for whose body is nothing is no loop (P753), read in the assembly
paslangc wrote, amd64 or with --arm arm64: a routine named with none=
has no branch back to a label of its own, and one named with some= has
at least one, so that the reading is not of an empty routine. main is
the program's main block."""
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later; see COPYING. No warranty.

import re
import sys


def routine(lines, name):
    """The lines of a routine, from its label to the end of its frame."""
    label = re.compile(r"^pas_main:$" if name == "main" else rf"^p_f\.\d+_\d+_{re.escape(name)}:$")
    starts = [i for i, l in enumerate(lines) if label.match(l)]
    if len(starts) != 1:
        raise SystemExit(f"check_forgone: {len(starts)} routines named {name}")
    end = next((i for i in range(starts[0], len(lines)) if lines[i].strip() == ".cfi_endproc"), None)
    if end is None:
        raise SystemExit(f"check_forgone: {name} has no end")
    return lines[starts[0]:end]


def back_edges(body, arm):
    at = {}
    for i, l in enumerate(body):
        m = re.match(r"^(\.L\w+):$", l)
        if m:
            at[m.group(1)] = i
    if arm:
        jump = re.compile(r"^\s+(?:b|b\.[a-z]+|cbz|cbnz|tbz|tbnz)\s+(?:[^,]+,\s*)*(\.L\w+)$")
    else:
        jump = re.compile(r"^\s+j[a-z]+\s+(\.L\w+)$")
    found = []
    for i, l in enumerate(body):
        m = jump.match(l)
        if m and m.group(1) in at and at[m.group(1)] <= i:
            found.append(f"{l.strip()} (line {i + 1} of the routine)")
    return found


def main():
    arm = "--arm" in sys.argv[1:]
    none = [a[5:] for a in sys.argv[1:] if a.startswith("none=")]
    some = [a[5:] for a in sys.argv[1:] if a.startswith("some=")]
    files = [a for a in sys.argv[1:] if not a.startswith("--") and "=" not in a]
    if len(files) != 1 or not none:
        raise SystemExit("usage: check_forgone.py file.s [--arm] none=routine ... [some=routine ...]")
    lines = open(files[0]).read().splitlines()
    said = []
    for name in none:
        body = routine(lines, name)
        edges = back_edges(body, arm)
        if edges:
            raise SystemExit(f"check_forgone: {name} loops in {files[0]}: {'; '.join(edges[:4])}")
        said.append(f"{name} has no branch back in its {len(body)} lines")
    for name in some:
        edges = back_edges(routine(lines, name), arm)
        if not edges:
            raise SystemExit(f"check_forgone: {name}, a loop with a body, has no branch back in {files[0]}: "
                             "the reading sees no loop anywhere")
        said.append(f"{name} has {len(edges)}")
    print(f"check_forgone: {', '.join(said)}, in {files[0]}")


if __name__ == "__main__":
    main()
