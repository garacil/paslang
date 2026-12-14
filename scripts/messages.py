#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Extract the paslang tool domain without a compiler or a Git checkout."""

import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
HEADER = r'''# Messages for the paslang compiler and debugger.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# This file is distributed under the same license as the paslang tools.
msgid ""
msgstr ""
"Project-Id-Version: paslang\n"
"Report-Msgid-Bugs-To: garacilb@gmail.com\n"
"MIME-Version: 1.0\n"
"Content-Type: text/plain; charset=UTF-8\n"
"Content-Transfer-Encoding: 8bit\n"
'''

# GNU xgettext has no Pascal front end. Match Pascal strings and comments
# first, so examples in help, source comments and generated assembly can
# never be mistaken for markers. The first argument must be a literal.
QUOTED = r"'(?:[^'\n]|'')*'"
TOKEN = re.compile(QUOTED + r"|\{[^}]*\}|\(\*.*?\*\)|//[^\n]*|\w+|[^\s]", re.S)
MESSAGE = re.compile(r"\s*\(\s*(" + QUOTED + r"(?:#10\s*\+\s*" + QUOTED + r")*)\s*([,)])")


def messages(source, path):
    previous = ""
    for token in TOKEN.finditer(source):
        word = token[0].lower()
        if word.startswith(("{", "(*", "//")):
            continue
        if word in ("die", "fail", "refuse", "refuselocated") and re.match(r"\s*\(\s*'", source[token.end():]):
            line = source.count("\n", 0, token.start()) + 1
            raise ValueError(f"{path}:{line}: mark the diagnostic with ToolText or ToolFormat")
        if word in ("tooltext", "toolformat") and previous != "function":
            location = f"{path}:{source.count(chr(10), 0, token.start()) + 1}"
            match = MESSAGE.match(source, token.end())
            formatted = word == "toolformat"
            if not match or match[2] != ("," if formatted else ")"):
                raise ValueError(f"{location}: expected a literal message")
            msg = "\n".join(s[1:-1].replace("''", "'") for s in re.findall(QUOTED, match[1]))
            slots = sorted(re.findall(r"%(\d+)", msg))
            if not msg or (formatted and (not slots or len(slots) > 9 or
                    slots != [str(i + 1) for i in range(len(slots))])):
                raise ValueError(f"{location}: invalid message or slots in {msg!r}")
            yield msg, formatted, location
        previous = word


def extract():
    inputs = [*ROOT.glob("cmd/*/*.paslang"), *ROOT.glob("src/compiler/*.paslang"),
              ROOT / "src/lib/paslib.paslang", ROOT / "src/lib/pasdebug.paslang"]
    references = defaultdict(list)
    formats = {}
    for path in sorted(inputs):
        source = path.read_text(encoding="utf-8")
        for msg, formatted, location in messages(source, path.relative_to(ROOT)):
            if formats.setdefault(msg, formatted) != formatted:
                raise ValueError(f"{location}: inconsistent use of {msg!r}")
            references[msg].append(location)
    output = [HEADER]
    for msg, locations in sorted(references.items()):
        output.append("#: " + " ".join(dict.fromkeys(locations)))
        if formats[msg]:
            output.append("#, qt-format")
        output.append("msgid " + json.dumps(msg, ensure_ascii=False))
        output.append('msgstr ""\n')
    return "\n".join(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = extract().encode("utf-8")
    if args.check:
        if args.output.read_bytes() != data:
            sys.exit(f"{args.output} is stale. Run make pot and update the translations.")
    else:
        args.output.write_bytes(data)


if __name__ == "__main__":
    main()
