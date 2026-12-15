# Reproducing the first paslang compiler

Germán Luis Aracil Boned <garacilb@gmail.com>

A new machine needs one archive. Each contains the assembly of
paslangc 1.1.157 for the base processor, a linker script and a manifest.
GNU as and ld build the first executable locally. The preferred source
for editing that compiler is the [historical Pascal tree](https://github.com/garacil/paslang/tree/84b2858026660602e371e6a66cf747ec037c8f4a).

| Archive | Generation on GNU/Linux amd64 | SHA-256 of the entire archive |
|---|---|---|
| `seed-amd64.tar.xz` | native, `-cpu base` | `61d00078d6f66d262447ed24ea71be4282eb12235520d2b8f6ebcd03acdd724b` |
| `seed-arm64.tar.xz` | cross, `-target arm64 -cpu base` | `c2d9da27afd231fa1afcad285512248588fd80448df9bdbb1ea128d214732f9d` |

## Check what you received

Run `make check-seeds` in a source distribution or a configured build
directory. This needs GNU Make and Python 3 with lzma support. It reads
both archives without executing their contents. It checks the external
digests in [bootstrap_seed.py](../scripts/bootstrap_seed.py), the complete
member lists, permissions, manifest, assembly order, linker arguments
and all 44 internal SHA-256 entries. A separate set of small test archives
exercises the rejection paths. To inspect one link command and its inputs
directly, run `tar -xOf bootstrap/seed-arm64.tar.xz manifest.json`.

The [Makefile](../Makefile) tries `bindir/paslangc` and then the build
directory's `bin/paslangc`. `BOOT_MIN` is the oldest version accepted as
a host, currently 1.1.156. The [compiler program](../cmd/paslangc/paslangc.paslang)
checks the same minimum. Without an eligible host, make selects the seed
of the machine running the build and verifies it with `--shipped`.
The seed compiler compiles today's sources. The resulting compiler
compiles them again. Each stage regenerates its core unit interfaces.

## Repeat the historical build twice

Use an unpacked source distribution plus a full local Git checkout,
or run directly in a full checkout. The checkout needs the two commits
below. A shallow clone of the latest revision usually lacks them.
From a clean build directory configured against the distribution, run

```sh
make reproduce-seeds SEED_REPOSITORY=/path/to/full/paslang > seeds.log 2>&1
```

In a full checkout just run `make reproduce-seeds`. It works offline,
uses a fresh directory under `build/` per pass and removes those temporary
trees on exit. Use a writable work path without spaces. The historical
recipe runs on GNU/Linux amd64 with the [build prerequisites](../INSTALL),
Git, GNU tar, xz and AArch64 GNU binutils. The drivers use `/usr/bin/as`,
`/usr/bin/ld`, `/usr/bin/aarch64-linux-gnu-as` and
`/usr/bin/aarch64-linux-gnu-ld`. Generation requires no emulator or installed
paslang. The two builds share the following pinned inputs.

1. [b0709abb90058de147227ce5c2b6a7469c7ac685](https://github.com/garacil/paslang/tree/b0709abb90058de147227ce5c2b6a7469c7ac685)
   contains the 1.1.156 sources and an older amd64 seed, 1.1.110,
   SHA-256 `35001face65222bbcbc1d3e0fdc7d4a739d9f438607dd47f540b09f3c2918b35`.
   The parent accepts 1.1.110. Its Makefile starts with an empty prefix
   and runs `make SELF_CPU=base bin/paslangc`, including the self-build.
2. [84b2858026660602e371e6a66cf747ec037c8f4a](https://github.com/garacil/paslang/tree/84b2858026660602e371e6a66cf747ec037c8f4a)
   contains the 1.1.157 sources. The [reconstruction script](../scripts/reproduce_seeds.py)
   exports this revision **without either seed**. Its Makefile runs
   `make prefix=/path/to/parent SELF_CPU=base bootstrap-seed`, using
   the newly built 1.1.156. This intermediate step matters because
   1.1.110 miscompiled a nested loop in the later compiler.
3. The 1.1.157 compiler runs the historical `scripts/bootstrap_seed.py make`
   recipe for each target. The script's SHA-256 at both revisions is
   `e1db595c6a2a4d21bc81bf75976c2462feab169be2a8eee0e1be0636aaecfd3c`.
   The historical Makefile orders the inputs as `CORE_UNITS`, `SELF_UNITS`
   and `cmd/paslangc/paslangc.paslang`. Match each assembly basename to
   the same `.paslang` basename in `src/lib`, `src/compiler` or `cmd/paslangc`
   at that revision. The compiler emits the runtime with the program.

The historical script reads the compiler's `.link` file, replaces build
paths with local names and preserves argument order. It collects 21
assembly files and `link.ld`, computes their SHA-256 values and adds
`manifest.json`. It writes regular files in sorted order, mode 0644,
owner and group zero, timestamp zero, with xz preset 9. Each pass checks
every file against the distributed copy, including the manifest itself,
then compares the compressed archives byte for byte. The log records
member digests, link lines and tool versions. Compression tools can affect
the last comparison. A difference at either level fails the check.

## Assemble and run both compilers

On amd64, `make check-bootstrap` also needs the project's patched
QEMU user-mode runner, a C compiler for one test launcher and the
cross-binutils above. See [Building](../README.md#building) for the
extended test dependencies. With the runner already built under
`build/qemu-aarch64` the test can run offline. The test is part of
`make check`. To build just the two initial executables from the source
directory, choose fresh output directories and run

```sh
python3 -IB scripts/bootstrap_seed.py build --shipped amd64 \
    --seed bootstrap/seed-amd64.tar.xz --out build/seed-amd64
python3 -IB scripts/bootstrap_seed.py build --shipped arm64 \
    --seed bootstrap/seed-arm64.tar.xz --out build/seed-arm64 \
    --as aarch64-linux-gnu-as --ld aarch64-linux-gnu-ld --run build/qemu-aarch64
```

For each `name.s` the build uses `as --64 -g -o name.o name.s` on amd64
or `aarch64-linux-gnu-as -g -o name.o name.s` for arm64 on this host.
On a native arm64 host use the arm64 archive, native as and ld and omit
the runner. The linker command for both targets, with the appropriate
GNU linker, is

```sh
ld -o paslangc --gc-sections -T link.ld paslangc.o paslinux.o paslib.o \
    pasobject.o pasnum.o pasfmt.o pasast.o paslex.o pasiface.o pasquad.o \
    pashelp.o pasparse.o pasopt.o pasemit.o pasroutines.o passtr.o \
    pasmap.o pashash.o pastree.o pasjson.o pasheap.o
```

The builder runs `paslangc -v` and checks the version. The bootstrap test
then builds two current stages on each target, runs a hello program and
compares the arm64 assembly and linker script with the amd64 compiler's
cross output. The arm64 compilers and programs run under QEMU. The
assembler and linker run natively on amd64.

## What this establishes

On 15 December 2026 two isolated offline runs on GNU/Linux x86-64
(kernel 6.18.67, GNU Make 4.4.1, binutils 2.47, Python 3.14.10,
liblzma 5.8.5) reproduced both compressed archives exactly. These are
the reconstruction host and tools. The original commit identifies the
sources and compiler but does not record every original host detail.

The chain still trusts the earlier 1.1.110 assembly, the historical
sources, the local toolchain and the system executing them. Both runs
share that starting point. Matching results prove repeatability with
those inputs. An independently implemented compiler would be needed
for a separate check of that starting point.

For a new seed from today's sources use `make bootstrap-seed SEED_DIR=build/new-seeds`
on amd64. This generates a new pair for review. Keep it separate from
the historical outputs. When changing the distributed pair, update
the pins, the reconstruction inputs, the minimum version and this record
together.

See the historical source headers, [COPYING](../COPYING),
[COPYING.RUNTIME](../COPYING.RUNTIME), [LICENSE-GO](../LICENSE-GO)
and [NOTICE](../NOTICE). The compiler and build scripts carry GPLv3
or later terms. The additional permission on marked library units and
the emitted runtime has the scope stated in their notices.
