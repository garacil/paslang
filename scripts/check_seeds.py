#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check both distributed archives and exercise the reader before assembly."""
import io
import json
from pathlib import Path
import re
import sys
import tarfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from bootstrap_seed import read_seed, sha


def fixture(arch, change):
    # Small, non-executable payloads keep all the negative tests in memory.
    files = {"paslangc.s": b"program", "unit.s": b"unit", "link.ld": b"script"}
    sources = ["paslangc.s", "unit.s"]
    link = ["-o", "paslangc", "--gc-sections", "-T", "link.ld", "paslangc.o", "unit.o"]
    hashes = {n: sha(d) for n, d in files.items()}
    manifest = dict(version="1.1.157", arch=arch, assemble=sources, link=link, sha256=hashes)
    if change == "unchecked":
        del hashes["link.ld"]
        files["link.ld"] += b"\n"
    elif change == "modified":
        files["unit.s"] += b"\n"
    elif change == "missing":
        del files["unit.s"]
    elif change == "extra":
        files["extra.s"] = b"extra"
    elif change == "assembly":
        sources.append("unit.s")
    elif change == "order":
        link[-2:] = reversed(link[-2:])
    elif change == "target":
        manifest["arch"] = "other"
    files["manifest.json"] = (json.dumps(manifest, indent=1) + "\n").encode()
    names = sorted(files)
    if change == "duplicate":
        names.append("unit.s")
    data = io.BytesIO()
    with tarfile.open(fileobj=data, mode="w:xz", preset=0) as tar:
        for name in names:
            member = tarfile.TarInfo(name)
            member.size = len(files[name])
            if change == "mode":
                member.mode = 0o755
            tar.addfile(member, io.BytesIO(files[name]))
    return data.getvalue()


def version(text):
    return tuple(map(int, text.split(".")))


def check():
    makefile = (ROOT / "Makefile").read_text()
    minimum, = re.findall(r"^BOOT_MIN := (\d+\.\d+\.\d+)$", makefile, re.M)
    major, minor, patch = version(minimum)
    compiler = (ROOT / "cmd/paslangc/paslangc.paslang").read_text()
    if "{$if PASLANG_FULLVERSION < %d}" % (major * 1000000 + minor * 1000 + patch) not in compiler:
        sys.exit("BOOT_MIN differs from the compiler source")
    for arch in ("amd64", "arm64"):
        data = (ROOT / f"bootstrap/seed-{arch}.tar.xz").read_bytes()
        manifest, files = read_seed(data, arch)
        if version(manifest["version"]) < version(minimum):
            sys.exit(f"{arch} seed older than BOOT_MIN {minimum}")
        print(f"ok {arch} {manifest['version']} {len(files)} members {sha(data)}")
        read_seed(fixture(arch, None))
        controls = ("unchecked", "modified", "missing", "extra", "assembly", "order",
                    "target", "duplicate", "mode", "archive")
        for change in controls:
            try:
                if change == "archive":
                    read_seed(data + b"\0", arch)
                else:
                    read_seed(fixture(arch, change))
            except ValueError:
                continue
            sys.exit(f"accepted {arch} control {change}")
        print(f"ok {arch} rejected {len(controls)} seed controls")


if __name__ == "__main__":
    check()
