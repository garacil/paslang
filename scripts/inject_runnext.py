# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""gdb's half of scripts/check_runnext.py.

A routine that is made wakes a thread only when no thread is looking for
work and one is idle. Two moments in the life of a thread with nothing
to run fall between those two tests, and a routine made in either woke
nobody and was seen by nobody:

  spin  the thread has taken the last of its looks at the queues and is
        still counted among the threads that look: the maker sees it
        and wakes nobody.
  idle  the thread has given up that place and has not yet counted
        itself idle: the maker sees nobody looking and nobody idle, and
        every thread is started.

Each is a few instructions wide, so the debugger opens it
($runnext_place: 0 spin, 1 idle). With two processors the program has
one other thread. Once the routine that parks has run on it (Parked),
that thread comes back to look.

In spin it is caught at the end of its last look, with nothing found,
and its count of looks is set far from the end: it keeps looking, its
place kept, without leave to take a processor's next routine.

In idle it is caught where it is about to count itself idle and put
aside in the loop a thread waits in before it takes a next routine
(.qs_w), the count of that loop set far from its end: it does nothing
and reads nothing there.

The program is then told to go on (Caught): it makes the routine, and
rt_wakep, called by rt_pas, wakes nobody. When that call has returned
the thread is let go: in spin its count is set to its end; in idle it
is put back where it was. From there it runs as a thread the kernel had
held back at that moment.

Only breakpoints, memory writes and writes of the stopped thread's own
registers, which QEMU's stub serves as gdb does natively; and one
breakpoint at a time, on an instruction only one thread reaches: gdb
dies of a second thread's stop while it steps the first off a
breakpoint under QEMU's stub (finish_step_over).

Prints 'runnext: released' when the thread was let go.
"""
import re
import struct
import gdb

gdb.execute("set pagination off")
gdb.execute("set confirm off")
arm = gdb.selected_inferior().architecture().name() == "aarch64"
PC = "$pc" if arm else "$rip"
FAR = 1 << 40
place = gdb.convenience_variable("runnext_place")
idle = place is not None and int(place) == 1


def value(expression):
    return int(gdb.parse_and_eval(expression)) & 0xffffffffffffffff


def address(symbol):
    return value(f"(unsigned long)&'{symbol}'")


def word(at):
    return struct.unpack("<Q", gdb.selected_inferior().read_memory(at, 8))[0]


def code(symbol):
    """(address, text) of the instructions from a label to the next one."""
    try:
        text = gdb.execute(f"disassemble '{symbol}'", to_string=True)
    except gdb.error:
        return []
    found = []
    for line in text.splitlines():
        m = re.match(r"\s*(?:=>)?\s*0x([0-9a-f]+)\s+<\+\d+>:\s+(.*)", line)
        if m:
            found.append((int(m.group(1), 16), m.group(2).strip()))
    return found


def counted(symbols, pattern, what):
    """The first instruction after a label that counts a loop down, and
    the register it counts in."""
    for symbol in symbols:
        for at, text in code(symbol):
            m = re.search(pattern, text)
            if m:
                return at, m.group(1)
    raise gdb.GdbError(f"{what} was not found")


if idle:
    # Where a thread counts itself idle, and the loop it is put aside in.
    start = address(".ml_idle")
    aside = address(".qs_w")
    step, register = counted([".qs_w"], r"sub\s+(w\d+), \1, #0x1$" if arm else r"dec\s+%e(cx)$",
                             "the wait before a next routine is taken")
    register = register.replace("w", "x") if arm else "rcx"
else:
    # The instruction that counts a look down, in the loop of rt_mloop
    # (.ml_sp1 up to 1.3.118, so that the same script shows the fault there).
    step, register = counted([".ml_sp", ".ml_sp1"], r"sub\s+(x19), x19, #0x1$" if arm else r"dec\s+%(rbx)$",
                             "the count of a thread's looks")
    start = step
wake, spawn = address("rt_wakep"), address("rt_pas")
parked, caught, spinning = address("v_parked"), address("v_caught"), address("rt_nspinning")

point = gdb.Breakpoint(f"*{start:#x}", internal=True)
phase = "catch"
back = None
gdb.execute("continue" if arm else "run")
while gdb.selected_inferior().pid and gdb.selected_inferior().threads():
    pc = value(PC)
    if phase == "catch" and pc == start:
        ready = word(parked) == 1 and word(spinning) == (0 if idle else 1)
        if ready and idle:
            gdb.execute(f"set {PC} = {aside:#x}")
            gdb.execute(f"set ${register} = 0xffffffff")
        elif ready and value("$" + register) == 1:
            # The last look found nothing.
            gdb.execute(f"set ${register} = {FAR}")
        else:
            ready = False
        if ready:
            gdb.selected_inferior().write_memory(caught, struct.pack("<Q", 1))
            point.delete()
            point = gdb.Breakpoint(f"*{wake:#x}", internal=True)
            phase = "made"
    elif phase == "made" and pc == wake:
        back = value("$x30") if arm else word(value("$rsp"))
        if spawn <= back < spawn + 1024:
            point.delete()
            point = gdb.Breakpoint(f"*{back:#x}", internal=True)
            phase = "woke"
    elif phase == "woke" and pc == back:
        if word(spinning) != (0 if idle else 1):
            raise gdb.GdbError("the count of the threads that look changed while the thread was held")
        point.delete()
        point = gdb.Breakpoint(f"*{step:#x}", internal=True)
        phase = "queued"
    elif phase == "queued" and pc == step:
        if idle:
            gdb.execute(f"set {PC} = {start:#x}")
        else:
            gdb.execute(f"set ${register} = 1")
        point.delete()
        phase = "released"
        break
    gdb.execute("continue")
print(f"runnext: {phase}")
# Under QEMU the program's exit ends the run (scripts/inject_syscall_eintr.py).
if gdb.selected_inferior().pid and gdb.selected_inferior().threads():
    gdb.execute("continue")
