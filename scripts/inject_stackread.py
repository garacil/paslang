# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""gdb's half of scripts/check_stackread.py (P718).

The routine of the background collections reads its eventfd into a
local. An instruction of that path that loads the stack guard (G+16) is
given the value that asks for a move, as a cycle under PASLANG_GCVERIFY
writes it, so the stack moves there. At the system call the buffer must
lie in the stack the routine has now.

A stack that moves twice is back where it was: the stack it left is the
first one the cache of spare stacks gives out, and an address that the
first move left behind is good again after the second. So the reads
take turns: the stack moves at the checks of the routine and of the
read's loop, then at the prologue of the call that makes the system
call, where the address is in a register, then at both.

Every other read is answered -4 instead: the system call is given a
number that does not exist, as scripts/inject_syscall_eintr.py gives
it, and the result of the routine that made it is replaced where that
routine returns, so the path that repeats an interrupted call runs too,
with the stack moved before it. Not at the instruction after the system
call: QEMU runs that one too when gdb steps off the breakpoint at svc.

The guard word is the runtime's too. The request is written whatever
the word holds, as AskMoves of src/lib/pasheap.paslang writes it, and
written again each time the check comes back with the same stack: a
collection that stops the world writes its own marker there until the
routine yields. A check is done with when the routine's stack has
changed there, and every check that was asked must have moved it.

Prints 'stackread: N reads, M moves, unmoved: [...], outside: [...]'.
"""
import re
import struct
import gdb

gdb.execute("set pagination off")
gdb.execute("set confirm off")
arm = gdb.selected_inferior().architecture().name() == "aarch64"
G = "$x28" if arm else "$r14"
PC = "$pc" if arm else "$rip"
FRAME = "$x29" if arm else "$rbp"
BUFFER = "$x1" if arm else "$rsi"
NUMBER = "x8" if arm else "rax"
RESULT = "x0" if arm else "rax"
MOVE = 0xfffffffffffffadd
READER = "p_f.7_pasheap16_pasgccoordinator"
READ = "p_f.7_pasheap8_bootread"
CALL = "p_f.7_pasheap8_bootcall"
PLANS = ("loop", "call", "both")
wanted = gdb.convenience_variable("stackread_reads")
wanted = 6 if wanted is None else int(wanted)


def value(expression):
    return int(gdb.parse_and_eval(expression)) & 0xffffffffffffffff


def word(address):
    return struct.unpack("<Q", gdb.selected_inferior().read_memory(address, 8))[0]


def code(symbol):
    """The instructions of a routine: (address, text). A routine the
    linker dropped, every call of it written in line, has none."""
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


guard = re.compile(r"ldr\s+x\d+, \[x28, #16\]" if arm else r"0x10\(%r14\)")


def checks(symbol):
    return [address for address, text in code(symbol) if guard.search(text)]


reader_checks = checks(READER)
if len(reader_checks) < 2:
    raise gdb.GdbError("the reader's stack checks were not found")
loop_checks = set(reader_checks) | set(checks(READ))
call_checks = set(checks(CALL))
body = code(CALL)
calls = [i for i, (a, text) in enumerate(body) if text.startswith("svc" if arm else "syscall")]
if len(calls) != 1 or not call_checks:
    raise gdb.GdbError("the read's system call was not found")
call = body[calls[0]][0]

points = [gdb.Breakpoint(f"*{a:#x}", internal=True) for a in reader_checks]
reader = None
asked = {}
moved = set()
reads = moves = 0
unmoved = []
outside = []
answer = None
returns = set()
gdb.execute("continue" if arm else "run")
while gdb.selected_inferior().pid and gdb.selected_inferior().threads():
    pc, g = value(PC), value(G)
    if reader is None and pc in reader_checks:
        # Only now: the start of the program reads its quotas through
        # the same calls, before a stack can move.
        reader = g
        rest = (loop_checks - set(reader_checks)) | call_checks | {call}
        points += [gdb.Breakpoint(f"*{a:#x}", internal=True) for a in sorted(rest)]
    plan = PLANS[reads % len(PLANS)]
    if g != reader:
        pass
    elif pc in loop_checks or pc in call_checks:
        mine = plan == "both" or (plan == "call") == (pc in call_checks)
        if mine and pc not in moved:
            stack = (word(g), word(g + 8))
            if pc in asked and stack != asked[pc]:
                moved.add(pc)
                moves += 1
            else:
                asked[pc] = stack
                gdb.selected_inferior().write_memory(g + 16, struct.pack("<Q", MOVE))
    elif pc == call:
        low, high, buffer = word(g), word(g + 8), value(BUFFER)
        if not low <= buffer < high:
            outside.append(f"read {reads + 1} ({plan}): {buffer:#x} not in [{low:#x},{high:#x})")
        unmoved += [f"read {reads + 1} ({plan}): {a:#x}" for a in sorted(set(asked) - moved)]
        if not asked:
            unmoved.append(f"read {reads + 1} ({plan}): no check")
        asked = {}
        moved = set()
        reads += 1
        if reads % 2 == 1:
            gdb.execute(f"set ${NUMBER} = -1")
            # The frame of the routine holds its caller's frame and, above
            # it, the address it returns to, on both machines.
            answer = word(value(FRAME) + 8)
            if answer not in returns:
                returns.add(answer)
                points.append(gdb.Breakpoint(f"*{answer:#x}", internal=True))
        elif reads >= wanted:
            break
    elif pc == answer:
        gdb.execute(f"set ${RESULT} = -4")
        answer = None
    gdb.execute("continue")
for point in points:
    point.delete()
print(f"stackread: {reads} reads, {moves} moves, unmoved: {unmoved}, outside: {outside}")
# Under QEMU the program's exit ends the run (scripts/inject_syscall_eintr.py).
if gdb.selected_inferior().pid and gdb.selected_inferior().threads():
    gdb.execute("continue")
