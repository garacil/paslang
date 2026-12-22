# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check ReadLn across refills, including two readers waiting on one pipe."""
import fcntl
import os
from pathlib import Path
import re
import select
import subprocess
import sys
import tempfile

command = sys.argv[1:]
env = dict(os.environ, PASLANG_MAXPROCS="1", PASLANG_GCVERIFY="1", PASLANG_GCPOISON="1")


def framed(lines):
    return b"".join(f"{len(line)} {int(fed)}:".encode() + line for line, fed in lines)


def compare(output, lines):
    expected = framed(lines)
    if output != expected:
        first = next((i for i, (x, y) in enumerate(zip(output, expected)) if x != y),
                     min(len(output), len(expected)))
        raise RuntimeError(f"line framing or content differs at byte {first}")


def check_file(lines, *args, run_env=env):
    with tempfile.TemporaryFile() as source:
        for line, fed in lines:
            source.write(line)
            if fed:
                source.write(b"\n")
        source.seek(0)
        result = subprocess.run([*command, *args], stdin=source, stdout=subprocess.PIPE,
                                env=run_env, timeout=60, check=True)
        if args == ("frame",):
            source.seek(0)
            if result.stdout != source.read():
                raise RuntimeError("local, slice or global line changed after GC")
        else:
            compare(result.stdout, lines)


# Absolute delimiter positions cover either side of SIMD and refill edges.
# No LF occurs inside the payload. NUL, CR and non-UTF-8 bytes are data.
pattern = b"\0a\xffz\r"
# The first short line leaves 38 consumed bytes. The next line is longer
# than a complete window, so compaction must retain its unfinished prefix.
lines = [(b"x" * 37, True), (b"B" * (131072 - 39), True)]
start = 0
for position in (0, 15, 16, 31, 32, 63, 64, 4095, 8191, 16384, 24577, 131071, 131072):
    length = position - start
    lines.append(((pattern * ((length + 4) // 5))[:length], True))
    start = position + 1
# The last short refill ends without LF. Bytes left in the buffer beyond
# the valid input must never count as a delimiter.
lines.append((b"final\r\0", False))
check_file(lines)

# A line longer than 1 MiB leaves several binary records in its final
# read. The driver drops that line and collects before reading them.
huge = pattern * 209716
check_file([(huge + b"delimited", True), (b"", True), (b"tail\0\r\xff", True),
            (b"z" * 32749, True), (huge + b"unterminated\r\0", False)], "drop")

# With automatic collection disabled, HeapStat includes every prefix
# allocated during the read. Count complete windows even if the
# delimiter or EOF is found only in the next read.
no_gc = dict(env, PASLANG_GC="off", PASLANG_GCSTRESS="0")
check_file([(huge + b"delimited", True)], "allocation", run_env=no_gc)
fragment = (pattern * 26215)[:131072]
for fed in (True, False):
    check_file([(fragment[:-1], True), (fragment, fed)], "exact", run_env=no_gc)

# Reuse the window across different binary lines. Keep their results
# through mutation and collection. Exercise full and partial last
# windows, an empty line and EOF immediately after a complete window.
window = len(fragment)


def payload(n, tag):
    body = bytes([tag]) + pattern
    return (body * (n // len(body) + 1))[:n]


edges = [(2, -1), (2, 0), (2, 1), (8, 0), (8, 13), (9, -1)]
records = [(payload(k * window + delta, 65 + i), True)
           for i, (k, delta) in enumerate(edges)]
check_file(records + [(b"", True), (payload(3 * window, 90), False)])

# Consecutive matches at the same lane of different vectors must
# resolve in input order. The final short fragment has no delimiter.
for width in (16, 32):
    runs = [width * groups - 1 for groups in (1, 2, 4, 8, 9, 17)]
    records = [(bytes([65 + i]) * n, True) for i, n in enumerate(runs * 4)]
    check_file(records + [(b"", True), (b"tail", False)])

# Inspect the actual caller on both architectures. Locals receive a
# value, while the slice and the global still use the tracked store.
binary = Path(command[-1])
assembly = binary.with_suffix(".s")
if binary.parent == Path("."):
    assembly = Path("build") / assembly
body = assembly.read_text().split("p_f.0_10_checkframe:\n", 1)[1].split(".cfi_endproc", 1)[0]
reader = "p_f.11_pasroutines12_pasreadvalue"
calls = re.findall(r"^  (?:call|bl) (\S+)$", body, re.MULTILINE)
reads = [name for name in calls if name in (reader, "rt_readln")]
if reads != [reader, reader, "rt_readln", "rt_readln"]:
    raise RuntimeError(f"unexpected frame and heap reads in {assembly}: {reads}")
check_file([(b"", True), (b"field" + pattern * 13, True),
            (b"A" * 131089, True), (b"tail", False)], "frame")

# The local array and its checked consumer admit private copies. A
# consumer that saves the string and a mutation keep the normal path.
for proc, eligible in (("batch", True), ("escapes", False), ("changed", False),
                       ("viacall", False), ("viaarm", False)):
    label = f"p_f.0_{len(proc)}_{proc}:\n"
    section = assembly.read_text().split(label, 1)[1].split(".cfi_endproc", 1)[0]
    for entry in ("takelinebatch", "readinput", "droplinebatch"):
        called = f"p_f.11_pasroutines{len(entry)}_{entry}" in section
        if called != eligible:
            raise RuntimeError(f"unexpected {entry} selection for {proc}")


def digest(records):
    total = 0
    for data in records:
        n = len(data)
        value = n * 257 + data[0] * 17 + data[n // 2] * 7 + data[-1] if n else 0
        total = (total * 31 + value) & 0x7fffffff
    return total


def batch_input(records):
    return b"".join(line + b"\n" for line in records)


def batches(mode, data, expected, run_env=env):
    result = subprocess.run([*command, mode], input=data, stdout=subprocess.PIPE,
                            env=run_env, timeout=60, check=True)
    if result.stdout != f"{expected}\n".encode():
        raise RuntimeError(f"{mode} expected {expected}, got {result.stdout!r}")


small = [payload(30 + i, 65 + i % 26) for i in range(64)]
large = [payload(n, 65 + i) for i in range(8)
         for n in (4095, 4096, 8191, 8192, 16387, 65539, 17, 197)]
for records, repeats in ((small, 512), (large, 8)):
    batches("batches", batch_input(records) * repeats, digest(records * repeats), no_gc)
batches("unwind", batch_input(large + small), digest(small))
batches("overlap", batch_input(large + small), f"{digest(large)} {digest(small)}")
batches("escape", b"first\nignored\nthird\nfourth\n" + batch_input(large), "first !ourth")
batches("publish", b"first\nignored\nthird\nfourth\n" + batch_input(small), "first fourth")

# Withhold the second batch until Early has returned its storage.
read_fd, write_fd = os.pipe()
try:
    os.set_blocking(read_fd, False)
    with subprocess.Popen([*command, "parkbatch"], stdin=read_fd, stdout=subprocess.PIPE,
                          env=env) as child:
        try:
            subprocess.run(["cat"], input=batch_input(small), stdout=write_fd, timeout=60, check=True)
            if not select.select([child.stdout], [], [], 60)[0] or child.stdout.readline() != b"released\n":
                raise RuntimeError("batch return blocked behind input")
            subprocess.run(["cat"], input=batch_input(large), stdout=write_fd, timeout=60, check=True)
            os.close(write_fd)
            write_fd = -1
            out, _ = child.communicate(timeout=60)
            if child.returncode or out != f"{digest(small)} {digest(large)}\n".encode():
                raise RuntimeError("parked batch changed after GC")
        finally:
            if child.poll() is None:
                child.kill()
finally:
    os.close(read_fd)
    if write_fd >= 0:
        os.close(write_fd)

# Fill the cached block, exceed it, cross whole input windows, then
# reach EOF with no LF. Exercise the same path under forced collections.
stress = [b"", b"x", payload(8191, 67)] + [payload(65539, 68 + i) for i in range(20)]
stress += [huge, b"tail\x00\r"]
batches("stress", batch_input(stress)[:-1], digest(stress + [b""] * (64 - len(stress))),
        dict(env, PASLANG_GCSTRESS="1"))

# Reading from a directory fails. The reader treats a failed read as
# EOF, including when a second read follows the lookahead.
directory = os.open(".", os.O_DIRECTORY | os.O_RDONLY)
try:
    result = subprocess.run(command, stdin=directory, stdout=subprocess.PIPE,
                            env=env, timeout=60, check=True)
    compare(result.stdout, [])
    result = subprocess.run([*command, "stress"], stdin=directory, stdout=subprocess.PIPE,
                            env=env, timeout=60, check=True)
    if result.stdout != b"0\n":
        raise RuntimeError("batch did not see empty strings on read error")
finally:
    os.close(directory)

# Start the child before writing. The prefix exceeds two full windows
# plus the pipe's capacity, so two windows must have been consumed
# when the producer finishes writing. No LF or EOF has arrived yet.
def check_park(mode):
    read_fd, write_fd = os.pipe()
    gate_read, gate_write = os.pipe()
    try:
        os.set_blocking(read_fd, False)
        os.set_blocking(gate_read, False)
        capacity = fcntl.fcntl(write_fd, fcntl.F_GETPIPE_SZ)
        prefix = fragment + b"B" * len(fragment) + b"z" * (capacity + 8192)
        process = subprocess.Popen([*command, mode, str(gate_read)], stdin=read_fd,
                                   stdout=subprocess.PIPE, env=env, pass_fds=(gate_read,))
        try:
            # A failed reader cannot hang the test with a full input pipe.
            subprocess.run(["cat"], input=prefix, stdout=write_fd, timeout=60, check=True)
            os.write(gate_write, b"g")
            if not select.select([process.stdout], [], [], 60)[0] or process.stdout.readline() != b"waiting\n":
                raise RuntimeError("two readers did not park with a partial line")
            os.write(write_fd, b"end\nsecond\0\r")
            os.close(write_fd)
            write_fd = -1
            output, _ = process.communicate(timeout=60)
            if process.returncode:
                raise RuntimeError(f"parked readers exited with {process.returncode}")
            if mode == "parkframe":
                if output != prefix + b"end\n" + framed([(b"second\0\r", False)]):
                    raise RuntimeError("incorrect local field after waiting on a pipe")
            else:
                compare(output, [(prefix + b"end", True), (b"second\0\r", False)])
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
    finally:
        os.close(read_fd)
        os.close(gate_read)
        os.close(gate_write)
        if write_fd >= 0:
            os.close(write_fd)


check_park("park")
check_park("parkframe")
print("ok ReadLn frame and heap destinations, refill boundaries, retained binary lines, multiple matches, errors and two parked readers")
