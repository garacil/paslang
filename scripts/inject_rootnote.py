# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""gdb's half of scripts/check_rootnote.py.

rt_gcrootnote takes a place in the collector's list of routines with an
atomic add and writes the routine in it afterwards. A thread that runs
routines is never stopped between the two, but two threads are not
stopped at all: the one that polls while it is idle, which a collection
counts as stopped, and the monitor. Both ready the routines the
descriptors wake, and each ready is a note. The collector, which reads
the list with the world stopped, can therefore find a place taken and
not yet written. The window is two instructions wide, so the debugger
opens it.

testdata/gcrootnote makes a descriptor readable (its Announce) beside
a young mark it holds open, or before a collection. From then on the
first note written by a thread with no routine of its own, the monitor
or an idle one, is caught at the instruction that writes the routine,
and the thread is put aside in the loop a thread waits in before it
takes a next routine (.qs_w), the count of that loop set far from its
end: it does nothing and reads nothing there, its place in the list
taken and empty. Caught is written and the program lets the mark go on
to its last stop, after it has filled the list if that is asked for, or
begins the collection.

A collector that waits for the place calls pasheap's RootLogAwait. When
it does, the thread is caught again at the count of its loop and put
back on the instruction it was taken from, Released is written, and it
runs on as a thread the kernel had held back for that long. A runtime
without that wait reads the list with the place as it was, and the
program ends by itself.

Only breakpoints, memory writes and writes of the stopped thread's own
registers, and one breakpoint at a time (scripts/inject_runnext.py).

Prints 'rootnote: released' and the kind of thread when it was held and
let go, 'rootnote: held' when nothing waited for it.
"""
import re
import struct
import gdb

gdb.execute("set pagination off")
gdb.execute("set confirm off")
arm = gdb.selected_inferior().architecture().name() == "aarch64"
PC = "$pc" if arm else "$rip"
ROUTINE = "$x28" if arm else "$r14"
THREAD = "$x21" if arm else "$r13"
# the register the loop a thread is put aside in counts with: the note
# keeps the list's address in it
COUNT = "$x10" if arm else "$rcx"
FAR = 0xffffffff
STATE = 120


def value(expression):
    return int(gdb.parse_and_eval(expression)) & 0xffffffffffffffff


def address(symbol):
    return value(f"(unsigned long)&'{symbol}'")


def word(at):
    return struct.unpack("<Q", gdb.selected_inferior().read_memory(at, 8))[0]


def code(symbol):
    """(address, text) of the instructions from a label to the next one."""
    text = gdb.execute(f"disassemble '{symbol}'", to_string=True)
    found = []
    for line in text.splitlines():
        m = re.match(r"\s*(?:=>)?\s*0x([0-9a-f]+)\s+<\+\d+>:\s+(.*)", line)
        if m:
            found.append((int(m.group(1), 16), m.group(2).strip()))
    return found


def instruction(symbol, pattern, what):
    for at, text in code(symbol):
        if re.search(pattern, text):
            return at
    raise gdb.GdbError(f"{what} was not found")


store = instruction("rt_gcrootnote", r"str\s+x0, \[x10, x9, lsl #3\]$" if arm else r"mov\s+%rdi,-0x8\(%rcx,%rax,8\)$",
                    "the instruction that writes a routine in the list")
aside = address(".qs_w")
step = instruction(".qs_w", r"sub\s+w10, w10, #0x1$" if arm else r"dec\s+%ecx$",
                   "the wait before a next routine is taken")
monitor = address("rt_sysm")
caught, released = address("v_caught"), address("v_released")
try:
    awaited = address("p_f.7_pasheap12_rootlogawait")
except gdb.error:
    awaited = None

announce = address("p_f.0_8_announce")
point = gdb.Breakpoint(f"*{announce:#x}", internal=True)
phase = "start"
kind = ""
held = None
kept = 0
gdb.execute("continue" if arm else "run")
while gdb.selected_inferior().pid and gdb.selected_inferior().threads():
    pc = value(PC)
    if phase == "start" and pc == announce:
        point.delete()
        point = gdb.Breakpoint(f"*{store:#x}", internal=True)
        phase = "announced"
    elif phase == "announced" and pc == store:
        thread = value(THREAD)
        if value(ROUTINE) == 0 and (thread == monitor or word(thread + STATE) in (1, 5)):
            kind = "monitor" if thread == monitor else "idle"
            held = gdb.selected_thread().num
            kept = value(COUNT)
            gdb.execute(f"set {PC} = {aside:#x}")
            gdb.execute(f"set {COUNT} = {FAR}")
            gdb.selected_inferior().write_memory(caught, struct.pack("<Q", 1))
            point.delete()
            phase = "held"
            if awaited is not None:
                point = gdb.Breakpoint(f"*{awaited:#x}", internal=True)
    elif phase == "held" and awaited is not None and pc == awaited:
        point.delete()
        point = gdb.Breakpoint(f"*{step:#x}", internal=True)
        phase = "awaited"
    elif phase == "awaited" and pc == step and gdb.selected_thread().num == held:
        gdb.execute(f"set {COUNT} = {kept}")
        gdb.execute(f"set {PC} = {store:#x}")
        gdb.selected_inferior().write_memory(released, struct.pack("<Q", 1))
        point.delete()
        phase = "released"
        break
    gdb.execute("continue")
print(f"rootnote: {phase} {kind}".rstrip())
# Under QEMU the program's exit ends the run (scripts/inject_syscall_eintr.py).
if gdb.selected_inferior().pid and gdb.selected_inferior().threads():
    gdb.execute("continue")
