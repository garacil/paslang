#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check notices in a source distribution or an installed documentation directory."""
import argparse
import base64
import hashlib
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
NOTICES = ("AUTHORS", "COPYING", "COPYING.DOC", "COPYING.LESSER",
           "COPYING.RUNTIME", "LICENSE-GO", "LICENSE-UNICODE", "NOTICE")


# The original exception permits only verbatim redistribution. The
# additional scope for SysUtils lives in its own notice and in NOTICE.
EXCEPTION_SHA256 = "215ab879f2308641ed32225cc8f557e47724638f7e9860f5c7b915d89a0bcd86"
AUTHOR = "Germán Luis Aracil Boned <garacilb@gmail.com>"


def check_authorship():
    # A source archive has no .git directory. Test cases may carry their
    # notices after end. to preserve the positions of expected diagnostics.
    sources = [ROOT / "Makefile", ROOT / "configure"]
    extensions = {".paslang", ".inc", ".py", ".sh", ".go", ".rs", ".c", ".s",
                  ".patch", ".ps", ".html", ".mod", ".toml"}
    for directory in ("src", "cmd", "scripts", "examples", "testdata"):
        for path in (ROOT / directory).rglob("*"):
            if "build" in path.relative_to(ROOT).parts or "target" in path.relative_to(ROOT).parts:
                continue
            if path.suffix in extensions and path.is_file():
                sources.append(path)
    for path in sources:
        if AUTHOR.encode() not in path.read_bytes():
            raise ValueError(f"missing paslang author or email in {path.relative_to(ROOT)}")
    if not (ROOT / "AUTHORS").read_text(encoding="utf-8").startswith(AUTHOR):
        raise ValueError("unexpected project author")
    print(f"ok paslang author in {len(sources)} sources")


def check_runtime(units, libraries):
    paths = sorted(p for directory in ("lib", "rtl")
                   for p in (ROOT / "src" / directory).rglob("*.paslang"))
    names = {p.stem for p in paths}
    if not {"pasinotify", "sysutils"} <= names or len(names) != len(paths):
        raise ValueError("missing or duplicate runtime unit")
    if units is not None and sorted(units) != [p.relative_to(ROOT).as_posix() for p in paths]:
        raise ValueError("CORE_UNITS and LIB_UNITS differ from the runtime sources")
    for path in paths:
        header = path.read_text(encoding="utf-8").split("}", 1)[0]
        if ("Under Section 7 of GPL version 3" not in header or
                "paslang Runtime Library Exception" not in header or
                "version 1.0, in the file COPYING.RUNTIME" not in header):
            raise ValueError(f"missing runtime permission in {path}")
        if path.is_relative_to(ROOT / "src/rtl"):
            text = " ".join(header.split())
            scope = f"treating {path.relative_to(ROOT)} and its compiled forms as part of the Runtime Library"
            if scope not in text or "See NOTICE" not in text:
                raise ValueError(f"missing separate scope notice in {path}")
    emitter = ROOT / "src/compiler/pasemit.paslang"
    if not emitter.is_file():
        raise ValueError("missing runtime emitter")
    compilers = [*(ROOT / "src/compiler").glob("*.paslang"), *(ROOT / "cmd").rglob("*.paslang")]
    for path in compilers:
        header = path.read_text(encoding="utf-8").split("}", 1)[0]
        if path == emitter:
            if ("The runtime this file writes into the output of paslangc" not in header or
                    "Library Exception, version 1.0, in the file COPYING.RUNTIME" not in header):
                raise ValueError("missing permission on emitted runtime")
        elif "COPYING.RUNTIME" in header:
            raise ValueError(f"unexpected permission on compiler code in {path}")
    for path in ("NOTICE", "README.md", "docs/MANUAL.md", "scripts/distpkg.py"):
        text = (ROOT / path).read_text(encoding="utf-8")
        for term in ("src/rtl/sysutils.paslang", "pasinotify", "compiled forms",
                     "pasemit.paslang", "COPYING.RUNTIME"):
            if term not in text:
                raise ValueError(f"{path} lacks {term}")
    notice = " ".join((ROOT / "NOTICE").read_text(encoding="utf-8").split())
    if (AUTHOR + " grants the permission" not in notice or
            "treating this unit and its compiled forms as part of the Runtime Library" not in notice):
        raise ValueError("missing SysUtils permission in NOTICE")
    for directory in libraries:
        for unit in names:
            for ext in (".pi", ".o"):
                path = directory / (unit + ext)
                if not path.is_file() or not path.stat().st_size:
                    raise ValueError(f"missing or empty installed unit file {path}")
    print(f"ok runtime notices for {len(paths)} units and emitted runtime")


def check_zip_fixtures():
    # Keep the distribution reproducible from the synthetic cases alone.
    # An unindexed workbook would otherwise travel without being tested.
    directory = ROOT / "testdata/zip-password"
    remaining = set(directory.glob("*.zip"))
    rows = (directory / "cases.tsv").read_text(encoding="ascii").splitlines()
    for row in rows:
        label, name, _, _, _, _, _, expected = row.split("\t")
        path = directory / name
        if label.startswith("canonical-") or name != label + ".zip" or path not in remaining:
            raise ValueError(f"unexpected ZIP fixture: {name}")
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise ValueError(f"wrong ZIP fixture digest: {name}")
        remaining.remove(path)
    if remaining:
        raise ValueError(f"unindexed ZIP fixture: {min(remaining)}")
    print(f"ok {len(rows)} synthetic ZIP fixtures")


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
    parser.add_argument("--units", nargs="+", help="the core and library units from Make")
    parser.add_argument("--library", type=Path, action="append", default=[],
                        help="base SDK directory with compiled units")
    parser.add_argument("--objects", type=Path, nargs="+", default=[],
                        help="additional optimized objects in the installed SDK")
    args = parser.parse_args()
    if hashlib.sha256((ROOT / "COPYING.RUNTIME").read_bytes()).hexdigest() != EXCEPTION_SHA256:
        raise ValueError("original paslang Runtime Library Exception 1.0 changed")
    check_runtime(args.units, args.library)
    for path in args.objects:
        if not path.is_file() or not path.stat().st_size:
            raise ValueError(f"missing or empty installed level object {path}")
    for name in NOTICES:
        original = (ROOT / name).read_bytes()
        if not original or (args.installed and (args.installed / name).read_bytes() != original):
            raise ValueError(f"empty or mismatched notice: {name}")
    if not args.installed:
        check_authorship()
        check_invoice()
        check_zip_fixtures()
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
