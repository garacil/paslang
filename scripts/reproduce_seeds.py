#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rebuild both shipped archives twice using only local historical Git objects."""
import argparse
from pathlib import Path
import platform
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from bootstrap_seed import SHIPPED, read_seed, sha

PARENT = "b0709abb90058de147227ce5c2b6a7469c7ac685"
GENERATOR = "84b2858026660602e371e6a66cf747ec037c8f4a"
INITIAL = "35001face65222bbcbc1d3e0fdc7d4a739d9f438607dd47f540b09f3c2918b35"
TOOLS = dict(PATH="/usr/bin:/bin", LC_ALL="C", GIT_NO_LAZY_FETCH="1", GIT_NO_REPLACE_OBJECTS="1")
INPUTS = ["Makefile", "scripts/bootstrap_seed.py", "src/lib", "src/compiler",
          "cmd/paslangc", "testdata/hello.paslang", "README.md", "COPYING",
          "COPYING.RUNTIME", "COPYING.DOC", "LICENSE-GO"]


def rebuild(repository, work):
    # No inherited make variables, installed SDK, prior stages or working-tree
    # files. Like Go's cmd/dist/build.go, isolate the entire bootstrap per run.
    env = dict(TOOLS, HOME=str(work), TMPDIR=str(work))
    parent, generator = work / PARENT, work / GENERATOR
    for tree in (parent, generator):
        paths = INPUTS + (["bootstrap/seed-amd64.tar.xz"] if tree == parent else [])
        tree.mkdir()
        archive = subprocess.check_output(
            ["git", "-C", repository, "archive", tree.name, "--", *paths], env=env)
        subprocess.run(["tar", "-xf", "-"], cwd=tree, input=archive, env=env, check=True)
        print(f"source {tree.name} generator {sha((tree / 'scripts/bootstrap_seed.py').read_bytes())}")
    initial = (parent / "bootstrap/seed-amd64.tar.xz").read_bytes()
    if sha(initial) != INITIAL or (generator / "bootstrap").exists():
        sys.exit("unexpected bootstrap inputs")
    print(f"starting amd64 seed {read_seed(initial)[0]['version']} {INITIAL}", flush=True)

    for tree, prefix, target, version in (
            (parent, work / "empty", "bin/paslangc", "1.1.156"),
            (generator, parent, "bootstrap-seed", "1.1.157")):
        subprocess.run(["make", f"prefix={prefix}", "SELF_CPU=base", target],
                       cwd=tree, env=env, check=True)
        banner = subprocess.check_output(["bin/paslangc", "-v"], cwd=tree, env=env, text=True)
        if version not in banner.split():
            sys.exit(f"expected compiler {version}, got {banner!r}")
    for arch in SHIPPED:
        path = Path(f"bootstrap/seed-{arch}.tar.xz")
        actual, expected = (generator / path).read_bytes(), (ROOT / path).read_bytes()
        manifest, files = read_seed(actual)
        reference, shipped = read_seed(expected, arch)
        if manifest["link"] != reference["link"] or manifest["assemble"] != reference["assemble"]:
            sys.exit(f"{arch}: differing assembly order or link command")
        print(arch, "ld", *manifest["link"])
        for name, body in sorted(shipped.items()):
            if files.get(name) != body:
                sys.exit(f"{arch}: different {name}")
            print(arch, sha(body), name)
        if actual != expected:
            sys.exit(f"{arch}: members match but archive bytes differ, check tar and liblzma")
        print(f"ok {arch} {len(files)} members and archive {sha(actual)}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", type=Path, default=ROOT, help="local full paslang checkout")
    args = parser.parse_args()
    if platform.machine() != "x86_64" or sys.platform != "linux":
        parser.error("this historical recipe needs GNU/Linux amd64 and AArch64 cross-binutils")
    print(f"host {platform.platform()} Python {platform.python_version()}, amd64 native, arm64 cross")
    for tool in ("git", "make", "as", "ld", "aarch64-linux-gnu-as", "aarch64-linux-gnu-ld", "xz"):
        version = subprocess.check_output([tool, "--version"], env=TOOLS, text=True)
        print(tool, version.splitlines()[0])
    for revision in (PARENT, GENERATOR):
        if subprocess.run(["git", "-C", args.repository, "cat-file", "-e", revision],
                          env=TOOLS).returncode:
            parser.error(f"missing historical commit {revision}, use --repository with a full checkout")
    for number in (1, 2):
        with tempfile.TemporaryDirectory(prefix=f"seeds-{number}-", dir=".") as name:
            print(f"reconstruction {number}", flush=True)
            rebuild(args.repository.resolve(), Path(name).resolve())


if __name__ == "__main__":
    main()
