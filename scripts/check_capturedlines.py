# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the closed table and its publication and mutation controls."""
import os
from pathlib import Path
import re
import subprocess
import sys

command = sys.argv[1:]
assembly = Path(command[-1]).with_suffix(".s").read_text()


def checked(text):
    for proc in ("privatetable", "escapes", "changed", "viacall", "viaarm"):
        label = f"p_f.0_{len(proc)}_{proc}:\n"
        body = text.split(label, 1)[1].split(".cfi_endproc", 1)[0]
        calls = re.findall(r"^  (?:call|bl) (\S+)$", body, re.MULTILINE)
        private = proc == "privatetable"
        for name in ("takelinebatch", "readinput", "droplinebatch"):
            if calls.count(f"p_f.11_pasroutines{len(name)}_{name}") != int(private):
                raise ValueError(f"{proc}: wrong selection of {name}")
        if private:
            if "rt_alloc" in calls or "rt_gcstorep" in calls or "p_f.0_5_value" not in calls:
                raise ValueError(f"{proc}: expected direct calls with no environment allocation")
        elif "rt_alloc" not in calls or "rt_readln" not in calls:
            raise ValueError(f"{proc}: missing ordinary closure path")


def value(s, bias):
    return bias + len(s) + (s[0] + s[-1] if s else 0)


small = [b"first", b"second", b"third", b"last"]
large = [b"a\0\xff", b"B" * 8193, b"", b"C" * 131077]
tail = [b"x", b"y", b"\0", b"\rz"]
data = b"".join(s + b"\n" for s in small * 4 + large + tail)
total = value(small[-1], 0) + value(b"!", 0) + len(small[1]) + value(small[2], 0)
for batch in (large, tail):
    for s in reversed(batch):
        total = (total * 31 + value(s, 6)) & 0x7fffffff
    total += value(batch[0], 29) + value(batch[3], 29)
expected = f"{total} {value(small[0], 29)}\nsecond\nlast\n".encode()

for stress in ("0", "50", "3"):
    env = {k: v for k, v in os.environ.items() if not k.startswith("PASLANG_GC")}
    env.update(PASLANG_MAXPROCS="4", PASLANG_GCSTRESS=stress)
    if stress == "3":
        env.update(PASLANG_GCVERIFY="1", PASLANG_GCPOISON="1")
    out = subprocess.run(command, input=data, stdout=subprocess.PIPE,
                         env=env, timeout=120, check=True).stdout
    if out != expected:
        raise RuntimeError(f"expected {expected!r}, got {out!r}")

checked(assembly)
for name in ("takelinebatch", "readinput", "droplinebatch"):
    try:
        checked(assembly.replace(f"_{name}\n", "_removed\n"))
    except ValueError:
        continue
    raise RuntimeError(f"missing {name} went undetected")
