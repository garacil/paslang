# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""P886. Run the linked collector and worker before the first thread starts.

Use the real futex mismatch path, stopping at rt_gcwork before a wait that
would sleep. Only the other workers and the timing of the next stop are
simulated. The program itself also runs normally outside the debugger.
"""
import gdb

inferior = gdb.selected_inferior()
arm = inferior.architecture().name() == "aarch64"
saved = "x19" if arm else "rbx"
worker = "x21" if arm else "r13"


def reg(name):
    return int(gdb.parse_and_eval("$" + name))


def setreg(name, value):
    gdb.execute(f"set ${name} = {value:#x}")


def addr(symbol):
    return int(gdb.parse_and_eval(f"(unsigned long)&'{symbol}'"))


def get(at):
    return int.from_bytes(inferior.read_memory(at, 8), "little")


def put(at, value):
    inferior.write_memory(at, value.to_bytes(8, "little"))


def check(ok, reason):
    if not ok:
        raise gdb.GdbError(reason)


heap, table = addr("rt_heapstate"), addr("rt_allm")
request, left, generation = heap + 200, heap + 208, heap + 216
# The first five Ms are the collector, an idle M, a system call with
# and without its P, and a new M that has not started yet.
states = [table + i * 128 + 120 for i in range(5)]
gc = table + 8 * 128
put(heap + 184, table)
put(heap + 232, gc)
put(heap + 504, 8)
put(heap + 344, len(states))
put(gc + 32, table)
put(gc + 184, 1)  # runtime stack, raw futex
setreg("x28" if arm else "r14", gc)
stack = reg("sp") & ~15
end, work = addr("rt_ioinit"), addr("rt_gcwork")
points = [gdb.Breakpoint(f"*{p:#x}", internal=True) for p in (end, work)]


def enter(symbol):
    setreg("sp", stack if arm else stack - 8)
    if arm:
        setreg("x30", end)
    else:
        put(stack - 8, end)
    setreg("x0" if arm else "rdi", heap)
    setreg("pc", addr(symbol))


def resume(until):
    gdb.execute("continue", to_string=True)
    check(reg("pc") == until, f"expected stop at {until:#x}")


def next_stop(number):
    # The other M has yet to reach its safe point.
    put(request, 0)
    put(states[1], 0)
    put(generation, number)
    put(left, 2)
    put(request, 1)


def counted(number):
    resume(work)
    if reg(saved) != number:
        # A stale snapshot makes the real FUTEX_WAIT return EAGAIN.
        resume(work)
    print(f"generation {number}: saved={reg(saved)} left={get(left)} state={get(states[1])}")
    check(reg(saved) == number and get(left) == 1 and get(states[1]) == 4,
          "one worker must leave exactly one other worker outstanding")


setreg(worker, table + 128)
next_stop(69)
enter("rt_gcstopm")
counted(69)  # uninterrupted control
check(reg("sp") % 16 == 0 if arm else reg("rsp") % 16 == 8,
      "misaligned stack on entry to rt_gcwork")
next_stop(70)
counted(70)  # the worker is still at its first wait when the next stop starts
put(request, 0)
put(states[1], 0)
put(generation, 71)
put(left, 0)
resume(end)

# A released M can still have seen the previous request in its outer
# polling loop. Stop just after the generation load, or at the return
# if the worker has already seen that the request has been withdrawn.
# Use a breakpoint since gdb may step over an entire atomic sequence.
code = inferior.architecture().disassemble(addr("rt_gcstopm"), addr("rt_gcidle"))
opcode, dest = ("ldar", "w19,") if arm else ("mov", "%ebx")
load = next((i for i in code if i["asm"].startswith(opcode) and dest in i["asm"]), None)
check(load is not None, "cannot locate the generation load in rt_gcstopm")
after = load["addr"] + load["length"]
sample = gdb.Breakpoint(f"*{after:#x}", internal=True)
setreg(saved, 0)
enter("rt_gcstopm")
gdb.execute("continue", to_string=True)
sample.delete()
check(reg("pc") == end or (reg("pc") == after and reg(saved) == 71),
      "worker neither sampled the generation nor returned")
next_stop(72)
if reg("pc") == end:
    enter("rt_gcstopm")
counted(72)

# Release while there is no successor. A stale mark must never survive.
put(request, 0)
put(states[1], 0)
put(left, 0)
put(generation, 73)
resume(end)
check(get(states[1]) == 0 and get(left) == 0, "stale stop on return")

# Exercise the other half of the protocol in the linked pasheap unit.
for at, value in zip(states, [0, 1, 2, 8, 1]):
    put(at, value)
enter("p_f.7_pasheap12_stoptheworld")
resume(end)
check([get(a) for a in states] == [0, 5, 6, 9, 5] and get(left) == 0 and get(request) == 1,
      "idle, syscall, retaken or newly allocated M missed")
# Replay the last acknowledgement with the new M already running.
# Its self-stop must reach zero, taking the wake path.
put(states[4], 0)
put(left, 1)
setreg(worker, table + 4 * 128)
enter("rt_gcstopm")
resume(work)
check(get(states[4]) == 4 and get(left) == 0, "last worker failed to stop")
enter("p_f.7_pasheap12_checkstopped")
resume(end)
enter("p_f.7_pasheap13_starttheworld")
for step in range(1000):
    if get(states[4]) == 0:
        break
    gdb.execute("stepi", to_string=True)
    check(get(states[1]) == 5 or get(request) == 0, "released an M under an old stop request")
    check(get(generation) == 73, "advanced generation before releasing all workers")
else:
    raise gdb.GdbError("release did not finish")
resume(end)
check([get(a) for a in states] == [0, 1, 2, 8, 0] and get(generation) == 74 and get(request) == 0,
      "incorrect state after release")
# P891. A bootstrap runtime above still needs a direct release to
# running. A current runtime may be asleep until after the next stop.
put(heap + 504, 8 | 256)
put(states[4], 4)
put(request, 1)
enter("p_f.7_pasheap13_starttheworld")
resume(end)
check(get(states[4]) == 10 and get(generation) == 75 and get(request) == 0,
      "a sleeping worker was published as running")
enter("p_f.7_pasheap12_stoptheworld")
resume(end)
check(get(left) == 0 and [get(a) for a in states] == [0, 5, 6, 9, 4],
      "successor did not reclaim the released worker exactly once")
enter("p_f.7_pasheap12_checkstopped")
resume(end)
enter("p_f.7_pasheap13_starttheworld")
resume(end)
check(get(states[4]) == 10 and get(generation) == 76, "second release lost")
# Below the allocation ceiling a refill can join a requested collection.
# An inspection must never initiate an extra collection and a running
# mark without a stop should allow the program to continue allocating.
put(heap + 256, (1 << 64) - 1)  # automatic collections off
for owner, waiting, expected in ((2, 1, 0), (1, 0, 0), (1, 1, 1)):
    put(heap + 224, owner)
    put(request, waiting)
    enter("p_f.7_pasheap5_gcdue")
    resume(end)
    check(reg("x0" if arm else "rax") == expected,
          f"unexpected refill decision for owner={owner} request={waiting}")
# A stopped stack can refer to adjacent slots on opposite sides of a
# full mark word. Only the middle 64 slots have already been marked.
# Exercise interior pointers, a partial word and a page outside the
# snapshot. The range reader must visit both unmarked neighbours.
put(request, 0)
put(heap + 224, 0)
base = 0x40000000
page = base + 8192
leaf, span, masks = table + 2048, table + 2112, table + 2304
words, marker = table + 2368, table + 2496
put(addr("v_pasheap.mbase"), base)
put(addr("v_pasheap.mend"), page + 8192)
put(addr("v_pasheap.snapshotactive"), 1)
put(addr("v_pasheap.spanindex"), leaf)
put(leaf, 0)
put(leaf + 8, span)
# A single page of 32-byte pointer-free records, all allocated.
for offset, value in ((0, page), (8, page + 8192), (16, 1), (24, 32),
                      (32, 256), (40, 1), (48, 256), (104, masks),
                      (112, 1), (128, 4), (136, 1 << 27)):
    put(span + offset, value)
full = (1 << 64) - 1
for i, value in enumerate((0, full, 1 << 1, 0)):
    put(masks + 8 * i, value)
slots = [base, page - 1, page + 64 * 32, page + 127 * 32 + 31,
         page + 128 * 32, page + 129 * 32, page + 65 * 32, page + 64 * 32 - 1]
for i, value in enumerate(slots):
    put(words + i * 8, value)
mark = addr("p_f.7_pasheap6_markin")
visit = gdb.Breakpoint(f"*{mark:#x}", internal=True)
enter("p_f.7_pasheap9_scanrange")
for i, name in enumerate(("x0", "x1", "x2") if arm else ("rdi", "rsi", "rdx")):
    setreg(name, (marker, words, words + 8 * len(slots))[i])
seen = []
while True:
    gdb.execute("continue", to_string=True)
    if reg("pc") == end:
        break
    check(reg("pc") == mark, "unexpected stop in the range scanner")
    seen.append(reg("x1" if arm else "rsi"))
visit.delete()
check([get(masks + 8 * i) for i in range(4)] == [1 << 63, full, 3, 0],
      "lost a neighbour of an already marked range")
check(seen == [slots[4], slots[5], slots[7]], f"unexpected slow mark visits {seen}")
# P889. A stop published between two searches must be acknowledged
# before the next search starts. Give the scheduler a valid M stack.
setreg(worker, table + 128)
put(table + 128 + 32, stack - 256)
put(addr("rt_bootcpus"), 4)
put(addr("rt_nproc"), 4)
next_stop(74)
search = gdb.Breakpoint(f"*{addr('rt_findrunnable'):#x}", internal=True)
enter(".ml_sp")
gdb.execute("continue", to_string=True)
search.delete()
check(reg("pc") == work and get(states[1]) == 4 and get(left) == 1,
      "another work search ran before acknowledging the collector")

# The unchanged generation must still reach rt_gcwork (above). Check
# release, a successor and a marking request while the M is polling.
put(addr("rt_bootcpus"), 8)
put(addr("rt_nproc"), 8)
poll = addr(".ags_spin" if arm else ".gs_spin")
point = gdb.Breakpoint(f"*{poll:#x}", internal=True)
next_stop(75)
enter("rt_gcstopm")
resume(poll)
check(reg(saved) == 75 and get(left) == 1, "wrong generation at first poll")
check(reg("x12" if arm else "rcx") == 256, "incorrect release poll budget")
next_stop(76)
resume(poll)
check(reg(saved) == 76 and get(left) == 1, "failed to join the successor stop")
put(heap + 520, get(heap + 520) + 1)
resume(work)
check(get(left) == 1 and get(states[1]) == 4, "marking counted twice")
next_stop(77)
enter("rt_gcstopm")
resume(poll)
put(request, 0)
put(states[1], 0)
put(generation, 78)
put(left, 0)
resume(end)
# P891. Let the collector win twice while this M is still polling
# the first generation. There is one other M outstanding throughout.
next_stop(80)
enter("rt_gcstopm")
resume(poll)
put(generation, 82)
resume(work)
check(reg(saved) == 82 and get(left) == 1 and get(states[1]) == 4,
      "reclaimed worker counted a second time")
put(request, 0)
put(states[1], 10)
put(generation, 83)
put(left, 0)
resume(end)
check(get(states[1]) == 0, "parked worker resumed without claiming its state")
# Let the polling worker win the race instead.
next_stop(84)
enter("rt_gcstopm")
resume(poll)
put(request, 0)
put(states[1], 10)
put(generation, 85)
put(left, 0)
resume(end)
check(get(states[1]) == 0, "polling worker resumed without claiming its state")
point.delete()

# P900. A small pool gives the collector a turn without surrendering
# a worker to the same futex wake. Check both kinds of stopped worker.
put(addr("rt_bootcpus"), 4)
put(addr("rt_nproc"), 4)
handoff = addr(".agr_yield" if arm else ".gr_yield")
point = gdb.Breakpoint(f"*{handoff:#x}", internal=True)
budget = "x12" if arm else "rsi"
put(addr("rt_nidle"), 0)
next_stop(90)
enter("rt_gcstopm")
resume(handoff)
# A brief scheduling delay can outlast the old 256 yields. Cross that
# boundary without sleeping or dropping the saved syscall result.
allowance = 1024
check(reg(budget) == allowance and get(left) == 1, "wrong handoff allowance")
resume(handoff)
check(reg(budget) == allowance - 1, "yield reset the allowance")
put(heap + 520, get(heap + 520) + 1)
resume(work)
check(get(left) == 1 and get(states[1]) == 4, "missed marking during handoff")
put(addr("rt_nidle"), 1)
next_stop(91)
enter("rt_gcstopm")
resume(handoff)
check(reg(budget) == 256, "extended handoff with an idle worker")
put(addr("rt_nidle"), 0)
put(request, 0)
put(states[1], 10)
put(generation, 92)
put(left, 0)
resume(end)
check(get(states[1]) == 0, "handoff skipped claim of released worker")

# Simulate a syscall returning with its P while the collector owns it.
# Stop before the syscall epilogue needs the real caller's saved frame.
retry = ".asy_x" if arm else ".sy_x"
park = addr(".asy_gcpark" if arm else ".sy_gcpark")
done = addr(".asy_ok" if arm else ".sy_ok")
stops = [gdb.Breakpoint(f"*{a:#x}", internal=True) for a in (park, done)]
put(generation, 93)
put(states[1], 6)
setreg(saved, 7341)
enter(retry)
resume(handoff)
check(reg(budget) == allowance, "missing syscall handoff")
setreg(budget, allowance - 256)
resume(handoff)
check(reg(budget) == allowance - 257 and reg(saved) == 7341,
      "lost syscall result after the short budget")
setreg(budget, 1)
resume(park)
check(reg(budget) == 0 and reg(saved) == 7341, "lost result during yield")
# A wake with the same generation stays on the slow path. Resume
# immediately after the sleep as if its FUTEX_WAIT had returned EINTR.
call = "bl" if arm else "call"
nap = next(i for i in inferior.architecture().disassemble(park, count=10)
           if i["asm"].startswith(call) and "<rt_napwait>" in i["asm"])
setreg("pc", nap["addr"] + nap["length"])
resume(park)
put(states[1], 2)
put(generation, 94)
resume(done)
check(get(states[1]) == 0 and reg(saved) == 7341, "syscall result lost")
put(states[1], 9)
enter(retry)
resume(park)
for stop in stops:
    stop.delete()
# More Ps than startup CPUs leave no spare core for active waiting.
put(addr("rt_bootcpus"), 2)
put(addr("rt_nproc"), 4)
next_stop(86)
enter("rt_gcstopm")
counted(86)
# On one CPU go straight to the original helper and futex path.
put(addr("rt_bootcpus"), 1)
put(addr("rt_nproc"), 1)
next_stop(87)
enter("rt_gcstopm")
counted(87)
point.delete()

# P889. Advance the monitor's monotonic clock without sleeping. A
# wake from idle can precede the first scan. Count 1 restarts the
# window after a retake. Neither deadline may change the other.
frame = stack - 512
clock = addr(".sm_clock")
boundary = gdb.Breakpoint(f"*{clock:#x}", internal=True)
put(frame + 32, 10000000)
put(frame + 56, 0)
for scans, now, deadline, expected in (
        (0, 1, 980001, 0), (1, 20000, 1000000, 1),
        (12, 999999, 1000000, 12), (13, 1000000, 1000000, 50),
        (50, 1800000, 1000000, 50), (1, 2000000, 2980000, 1),
        (2, 3100000, 2980000, 50)):
    put(frame + 24, scans)
    setreg("sp", frame)
    setreg("x0" if arm else "rax", now)
    setreg("pc", addr(".sm_window"))
    resume(clock)
    check(get(frame + 56) == deadline and get(frame + 24) == expected,
          "incorrect monitor probe window")
    check(get(frame + 32) == 10000000 and reg("x0" if arm else "rax") == now,
          "probe window changed the preemption clock")
boundary.delete()

# P900. Separate the trigger for young allocations from the limit on
# retained old bytes. The two thresholds use different live counts.
# Keep the time trigger inactive throughout this boundary test.
mib = 1024 * 1024
live = 96 * mib
full = table + 4096
put(full, 0)
put(gc + 184, 1)
setreg("x28" if arm else "r14", gc)
put(heap + 112, 4)
put(heap + 144, 257)
put(heap + 248, 2 * live)
put(heap + 256, 100)
put(heap + 272, live)
put(heap + 280, 0)
for field in ("backgroundpolicy", "coordinatorenabled", "adaptivemajors",
              "genautointerval", "genautomajors"):
    put(addr("v_pasheap." + field), 1)
put(addr("v_pasheap.gcminheapbytes"), 4 * mib)
put(addr("v_pasheap.majorcompletedat"), (1 << 63) - 1)
put(addr("v_pasheap.majorbaseline"), live)


def due(growth, young, major):
    put(heap + 240, live + growth)
    enter("p_f.7_pasheap13_allocationdue")
    setreg("x1" if arm else "rsi", full)
    resume(end)
    check((reg("x0" if arm else "rax") & 1) == young,
          f"wrong young trigger for {growth} bytes")
    check(get(full) == major, f"wrong full trigger for {growth} bytes")


due(84 * mib - 1, False, False)
due(84 * mib, True, False)
# With 96 MiB retained, a baseline of 72 MiB leaves exactly one
# third of that baseline in growth. The next retained byte is over.
put(addr("v_pasheap.majorbaseline"), 72 * mib)
due(84 * mib, True, False)
put(heap + 272, live + 1)
due(84 * mib, True, True)
# Outside automatic service pacing even this much growth is allowed.
for at, value in ((heap + 144, 256), (heap + 112, 5),
                  (addr("v_pasheap.explicitpolicy"), 1)):
    old = get(at)
    put(at, value)
    due(84 * mib, False, False)
    due(96 * mib, True, False)
    put(at, old)

print("ok collector generations")
