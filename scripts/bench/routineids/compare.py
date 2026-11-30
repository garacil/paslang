# This file is part of paslang's benchmarks.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# GPL version 3 or later. See COPYING.

"""Time the linked amd64 routine-ID reservation in a common counted loop."""
import argparse
import json
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import time

LANGUAGES = ("paslang", "go", "rust")


def reservation(binary, symbol, counter):
    listing = subprocess.check_output(
        ["objdump", "-d", "--no-show-raw-insn", "--disassemble=" + symbol, binary],
        text=True,
    )
    insns = re.findall(r"^\s*[0-9a-f]+:\t([^\n]+)", listing, re.MULTILINE)
    result = "%rax"
    if symbol == "rt_pas":
        # Bound the reservation by the live-count increment and G's ID store.
        start = next(i for i, insn in enumerate(insns) if "<rt_nlive>" in insn)
        store = next(i for i, insn in enumerate(insns[start + 1:], start + 1)
                     if re.fullmatch(r"movq?\s+%\w+,0xb0\(%rax\)", insn))
        result = insns[store].split()[1].split(",")[0]
        insns = insns[start + 1:store]
    else:
        insns = [s for s in insns[:insns.index("ret")] if s != "nop"]

    if sum(counter in insn for insn in insns) != 1:
        raise ValueError(f"{binary}: expected one reference to the ID counter")
    body = []
    for insn in insns:
        code, _, label = insn.partition("#")
        if counter in label:
            code, changed = re.subn(r"-?0x[0-9a-f]+\(%rip\)", "counter(%rip)", code)
            if changed != 1:
                raise ValueError(f"{binary}: unexpected counter address in {insn}")
        # The common loop owns R8 and RDI. The sequences under comparison
        # are straight-line and use only caller-saved RAX, RCX and RDX.
        if (not re.match(r"(?:mov|lea|inc|add|lock xadd)[ql]?\s", code)
                or set(re.findall(r"%\w+", code)) - {
                    "%rax", "%eax", "%rcx", "%ecx", "%rdx", "%edx", "%rip"}):
            raise ValueError(f"{binary}: unsupported reservation instruction {insn}")
        body.append(code.strip())
    if not any(s.startswith("lock xadd") for s in body):
        raise ValueError(f"{binary}: expected a locked fetch-add")
    return body, result


def build_loop(directory, language, symbol, counter):
    binary = directory / language
    body, result = reservation(binary, symbol, counter)
    instructions = "\n    ".join(body)
    asm = directory / (language + "-loop.S")
    asm.write_text(f""".text
.globl loop
.type loop,@function
loop:
    xor %r8d, %r8d
.p2align 5
.Lnext:
    {instructions}
    addq {result}, %r8
    decq %rdi
    jne .Lnext
    mov %r8, %rax
    ret
.size loop,.-loop
.bss
.balign 64
counter: .zero 64
.section .note.GNU-stack,"",@progbits
""")
    subprocess.run(["cc", "-O3", "-pthread", asm, Path(__file__).with_name("driver.c"),
                    "-o", directory / (language + "-loop")], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="contains paslang, go and rust executables")
    parser.add_argument("--one-cpu", type=int, required=True)
    parser.add_argument("--eight-cpus", type=int, nargs=8, required=True)
    args = parser.parse_args()
    directory = args.directory.resolve()
    if (len(set(args.eight_cpus)) != 8
            or not {args.one_cpu, *args.eight_cpus} <= os.sched_getaffinity(0)):
        parser.error("select eight distinct available CPUs and one available CPU")
    build_loop(directory, "paslang", "rt_pas", "<rt_goidseq>")
    build_loop(directory, "go", "main.ticket", "<main.last>")
    build_loop(directory, "rust", "ticket", "4LAST>")
    results = []
    for cpus in ([args.one_cpu], args.eight_cpus):
        times = {lang: [] for lang in LANGUAGES}
        for trial in range(9):
            first = trial % len(LANGUAGES)
            for lang in LANGUAGES[first:] + LANGUAGES[:first]:
                cmd = ["taskset", "-c", ",".join(map(str, cpus)),
                       directory / (lang + "-loop"), str(len(cpus))]
                start = time.perf_counter_ns()
                run = subprocess.run(cmd, capture_output=True, check=True, timeout=30)
                elapsed_ms = (time.perf_counter_ns() - start) / 1_000_000
                if run.stdout != b"288000012000000\n" or run.stderr:
                    raise ValueError(f"{lang}: unexpected output {run.stdout!r} {run.stderr!r}")
                times[lang].append(elapsed_ms)
        results.append({"logical_cpus": cpus, "samples_ms": times,
                        "median_ms": {lang: median(values) for lang, values in times.items()}})
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
