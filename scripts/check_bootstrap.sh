#!/bin/sh
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later; see COPYING. No warranty.
# P262: paslangc from its own assembly, the seed, with as and ld alone,
# then two stages of the current sources; no other compiler anywhere
# (Reglas 9 and 15). Until P262 (P182 on) Free Pascal built the first
# compiler here.
set -eu
build_dir=$1
qemu=$2
shift 2
# Resolve the scripts link for inputs only. Both compiler stages and their
# temporary files must stay in the directory from which make ran the check.
srcdir=$(CDPATH= cd -P -- "$(dirname "$0")/.." && pwd -P)
# the rest: the core and compiler units in the Makefile's order
# One directory, emptied on each run and removed when the check passes:
# a failure stays for inspection, nothing accumulates in the build tree.
work_dir=$build_dir/check-bootstrap
rm -rf "$work_dir"
mkdir -p "$work_dir"
work_dir=$(readlink -f "$work_dir")
mkdir -p "$work_dir/build"

# Nothing in the build, its scripts or its tests runs Free Pascal: the
# word as a command, in the Makefile, configure and the scripts.
if grep -n -E '(^|[[:space:];|&(])fpc([[:space:]]|$)|"fpc"|\<HOSTC\>' Makefile "$srcdir/configure" scripts/*.sh scripts/*.py \
    | grep -v '^scripts/check_bootstrap.sh:'; then
    echo 'the build still names fpc as a command (Regla 15)'; exit 1
fi
for f in src/lib/*.paslang src/compiler/*.paslang src/rtl/*.paslang cmd/paslangc/*.paslang; do
    if grep -n -i -E '\{\$(ifdef|ifndef) (FPC|PASLANG)\}|\{\$mode ' "$f"; then
        echo "$f carries code for another compiler (Regla 15)"; exit 1
    fi
done

# amd64: the seed gives the boot compiler with as and ld alone.
python3 scripts/bootstrap_seed.py build --shipped amd64 --seed "$srcdir/bootstrap/seed-amd64.tar.xz" --out "$work_dir/seed" \
    > "$work_dir/seed.log" 2>&1 || { cat "$work_dir/seed.log"; exit 1; }
cat "$work_dir/seed.log"
for stage in 1 2; do
    boot="$work_dir/seed/paslangc"
    if test "$stage" = 2; then boot="$work_dir/native-1"; fi
    timeout 180 make --no-print-directory stage HOST="$boot" STAGE="$work_dir/native-$stage" \
        STAGE_DIR="$work_dir/stage-$stage" BUILDDIR="$work_dir/build" > "$work_dir/stage-$stage.log" 2>&1 || {
        cat "$work_dir/stage-$stage.log"; exit 1;
    }
done
echo "ok amd64 native seed -> stage 1 -> stage 2"
cc -std=c11 -O2 -Wall -Wextra -Werror -o "$work_dir/env-launcher" testdata/sysenvironment_launcher.c
for source in bootstrapcore quadconst valround valunsigned; do
    timeout 30 "$work_dir/native-2" -cpu base -Fu "$work_dir/stage-2/core" \
        -Fu "$work_dir/stage-2" \
        -o "$work_dir/$source-native" "testdata/$source.paslang"
    if test "$source" = bootstrapcore; then
        timeout 30 "$work_dir/env-launcher" "$work_dir/$source-native" > "$work_dir/$source.got"
    else
        timeout 30 "$work_dir/$source-native" > "$work_dir/$source.got"
    fi
    diff -u "testdata/$source.out" "$work_dir/$source.got"
done

# Start from the arm64 seed itself. Both compiler passes run under
# QEMU, even though the assembler and linker run on the amd64 host.
python3 scripts/bootstrap_seed.py build --shipped arm64 --seed "$srcdir/bootstrap/seed-arm64.tar.xz" --out "$work_dir/seed-arm" \
    --as /usr/bin/aarch64-linux-gnu-as --ld /usr/bin/aarch64-linux-gnu-ld --run "$qemu" \
    > "$work_dir/seed-arm.log" 2>&1 || { cat "$work_dir/seed-arm.log"; exit 1; }
cat "$work_dir/seed-arm.log"
boot="$work_dir/seed-arm/paslangc"
for stage in 1 2; do
    units="$work_dir/arm-$stage"
    log="$work_dir/arm-$stage.log"
    # As on amd64, each new compiler must write its own core interfaces
    # before building hello. The seed uses an older .pi format.
    timeout 2400 make --no-print-directory stage HOST="$boot" STAGE="$units/paslangc" \
        STAGE_RUN="$qemu" STAGECPU=base STAGE_DIR="$units" BUILDDIR="$work_dir/build" \
        > "$log" 2>&1 || { cat "$log"; exit 1; }
    grep -qx 'hello world' "$log" || { cat "$log"; exit 1; }
    echo "ok arm64 under QEMU stage $stage compiled and ran hello"
    boot="$units/paslangc"
done

# An independent current compiler must emit the same arm64 assembly.
cross="$work_dir/cross"
mkdir "$cross"
for u in "$@"; do
    b=$(basename "$u" .paslang)
    timeout 180 "$work_dir/native-2" -target arm64 -cpu base -c -Fu "$cross" -o "$cross/$b" "$u"
    cmp "$cross/$b.s" "$units/$b.s"
done
timeout 180 "$work_dir/native-2" -target arm64 -cpu base -Fu "$cross" -o "$cross/paslangc" cmd/paslangc/paslangc.paslang
cmp "$cross/paslangc.s" "$units/paslangc.s"
cmp "$cross/paslangc.ld" "$units/paslangc.ld"
echo "ok arm64 stage 2 and amd64 cross compiler agree on all assembly and linker script"
rm -rf "$work_dir"
echo 'ok bootstrap from the seed with as and ld (two stages each, amd64 native and arm64 under QEMU)'
