#!/usr/bin/env python3
"""Check select dispatch, the receive conversion, and the stepped local (P772)."""
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later

import re
import subprocess
import sys
from pathlib import Path


def after_select(path, name):
    text = Path(path).read_text()
    routine = re.search(rf"^p_f\.\d+_\d+_{name}:\n(.*?)^\s*\.cfi_endproc$", text, re.M | re.S)
    if routine is None:
        sys.exit(f"{path}: missing routine {name}")
    parts = re.split(r"^  (?:call|bl) rt_select$", routine[1], flags=re.M)
    if len(parts) != 2:
        sys.exit(f"{path}: expected one rt_select in {name}")
    return parts[1]


def verify_code(target, pick_file, bench_file):
    arm = target == "arm64"
    branch = r"^  (?:b\.\w+|cbn?z|tbn?z) " if arm else r"^  j(?!mp)\w+ "
    pick = after_select(pick_file, "pick")
    if len(re.findall(branch, pick, re.M)) > 2:
        sys.exit(f"{pick_file}: three distinct arms still test the final index")

    bench = after_select(bench_file, "run")
    add = re.search(r"^  fadd d" if arm else r"^  v?addsd ", bench, re.M)
    if add is None:
        sys.exit(f"{bench_file}: missing addition in the receive loop")
    dispatch = bench[:add.start()]
    if re.search(branch, dispatch, re.M):
        sys.exit(f"{bench_file}: identical receive arms still branch on the selected index")
    conv = list(re.finditer(r"^  scvtf d" if arm else r"^  v?cvtsi2sd\w* ", dispatch, re.M))
    if len(conv) != 1:
        sys.exit(f"{bench_file}: expected one conversion, found {len(conv)}")
    if arm:
        store = r"^  (?:str|stur|stp) .*\[(?:sp|x29)\b"
    else:
        store = r"^  (?:push\w* |\w+ [^\n]*,\s*[^,\n]*\(%r(?:sp|bp)\)\s*$)"
    if re.search(store, dispatch[conv[0].end():], re.M):
        sys.exit(f"{bench_file}: stack store between the conversion and the addition")


def verify_step(program, runner):
    lines = Path("testdata/selectjoin.paslang").read_text().splitlines()
    start = lines.index("procedure Stepped(a, b: TChannel);")
    end = lines.index("end;", start)
    first, second = [i + 1 for i in range(start, end) if "Recv(" in lines[i]]
    commands = (f"b {first}\nb {second}\nc\np value\nn\np value\n"
                "c\np value\nn\np value\nd 1\nd 2\nc\n")
    session = subprocess.run([*runner, program, "--debug-mode"], input=commands, text=True,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60, check=True)
    values = re.findall(r"^value = (.*)$", session.stdout, re.M)
    if values != ["0.000000", "13.000000", "13.000000", "-7.000000"] or "ok selectjoin\n" not in session.stdout:
        sys.exit(f"{program}: debugger did not see both selected assignments\n{session.stdout}")


if __name__ == "__main__":
    target, pick_file, bench_file, debug, *runner = sys.argv[1:]
    verify_code(target, pick_file, bench_file)
    verify_step(debug, runner)
    print(f"ok select join {target}")
