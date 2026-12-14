#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check notices in a source distribution or an installed documentation directory."""
import argparse
import base64
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
NOTICES = ("AUTHORS", "COPYING", "COPYING.DOC", "COPYING.LESSER",
           "COPYING.RUNTIME", "LICENSE-GO", "LICENSE-UNICODE", "NOTICE")


def check_invoice():
    # The font corpus is distributed even on hosts without the reference manuals
    # needed to regenerate it. Check both embedded copies without external tools.
    samples = ROOT / "testdata/pdfreal"
    if (samples / "edge.pdf").exists():
        raise ValueError("obsolete invoice in the source distribution")
    pdf = (samples / "chromium.pdf").read_bytes()
    names = re.findall(rb"/BaseFont\s*/[A-Z]{6}\+([^\s/<>]+)", pdf)
    allowed = {b"LiberationSans", b"LiberationSans-Bold", b"LiberationSerif"}
    if set(names) != allowed or pdf.count(b"/ToUnicode") != 3:
        raise ValueError(f"unexpected Chromium font subsets: {names}")
    expected = (samples / "chromium.txt").read_bytes()
    for corpus, label, content in (
        ("pdftext", b"real_chromium", pdf),
        ("pdffont", b"real_chromium_nomap", pdf.replace(b"/ToUnicode", b"/Tounicode")),
    ):
        rows = (ROOT / f"testdata/{corpus}.txt").read_bytes().splitlines()
        if any(row.startswith(b"real_edge") for row in rows):
            raise ValueError(f"{corpus} still contains the obsolete invoice")
        records = [row.split(b"\t") for row in rows if row.startswith(label + b"\t")]
        if records != [[label, b"text", base64.b64encode(content), base64.b64encode(expected)]]:
            raise ValueError(f"{corpus} does not match the Chromium invoice and expected text")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--installed", type=Path, help="directory with the installed notices")
    args = parser.parse_args()
    for name in NOTICES:
        original = (ROOT / name).read_bytes()
        if not original or (args.installed and (args.installed / name).read_bytes() != original):
            raise ValueError(f"empty or mismatched notice: {name}")
    if not args.installed:
        check_invoice()
        notice = (ROOT / "NOTICE").read_text(encoding="utf-8")
        for attribution in ("The Go Authors", "Unicode, Inc.", "Copyright 2002-2019 Adobe",
                            "WHATWG", "IETF Trust", "Yann Collet", "The simdjson authors",
                            "Sun Microsystems", "Stephen L. Moshier", "CORE-MATH",
                            "Free Software Foundation", "COPYING.LESSER"):
            if attribution not in notice:
                raise ValueError(f"NOTICE lacks {attribution}")
    print(f"ok {len(NOTICES)} distribution notices in {args.installed or ROOT}")


if __name__ == "__main__":
    main()
