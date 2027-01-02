# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later; see COPYING. No warranty.
"""Exercise the last-sleeper detector and publication of a reused M.

Before other threads start, run the real detector with pending capacity,
a queued poller wake and a genuine last sleeper. Then observe the reused
M being counted during the real handoff and let the fixture finish.
"""
import gdb

arm = gdb.selected_inferior().architecture().name() == "aarch64"
pc, sp = ("pc", "sp") if arm else ("rip", "rsp")
replacement = "x23" if arm else "r12"
fresh = "x24" if arm else "rbp"


def value(expression):
    return int(gdb.parse_and_eval(expression))


def word(name):
    return value("*(unsigned long long*)&" + name)


def setword(name, number):
    gdb.execute(f"set *(unsigned long long*)&{name} = {number}")


def setregister(name, number):
    # Changing SP/FP invalidates unwinding. Always write the hardware
    # frame, never a cached caller's saved register on the runtime stack.
    gdb.invalidate_cached_frames()
    gdb.newest_frame().select()
    gdb.execute(f"set ${name} = {number}")


# QEMU's user-mode stub stops the selected thread. At the end of rt_initsched the
# boot thread has set up the Ps and M0. Sysmon starts later, so the
# detector sees stable scheduler counters in each case.
boot = gdb.Breakpoint("*'.is_done'", internal=True)
gdb.execute("continue" if arm else "run")
if boot.hit_count != 1 or len(gdb.selected_inferior().threads()) != 1 or word("rt_mstarted") != 1:
    raise gdb.GdbError("detector probe requires the initialized scheduler with one M")
boot.delete()
names = ("rt_msleep", "rt_nspinning", "rt_wakesig", "rt_nlive")
snapshot = {name: word(name) for name in names}
register_names = ([f"x{index}" for index in range(31)] + ["sp", "pc", "cpsr"] if arm else
                  ["rax", "rbx", "rcx", "rdx", "rsi", "rdi", "rbp", "rsp",
                   *[f"r{index}" for index in range(8, 16)], "rip", "eflags"])
registers = {name: value("$" + name) for name in register_names}
resume = registers[pc]
saved_stack = None
if not arm:
    # The return PC, saved count and call to rt_anytimer each use a word.
    saved_stack = bytes(gdb.selected_inferior().read_memory(registers[sp] - 24, 24))

# Before the first spawn there is no sysmon or other M. Exercise the
# transition itself and each exclusion independently, with nlive = 1.
def first_syscall():
    inferior = gdb.selected_inferior()
    g = value("(unsigned long)&rt_g")
    m = value("(unsigned long)&rt_allm")
    count = value("(unsigned long)&rt_heapstate") + 144
    top = (registers[sp] - 16) & ~15
    saved = [(a, inferior.read_memory(a, n).tobytes()) for a, n in
             ((top - 16, 24), (g + 32, 32), (g + 184, 4), (m + 88, 8),
              (m + 120, 8), (count, 8))]

    def put(addr, number):
        inferior.write_memory(addr, number.to_bytes(8, "little"))

    def get(addr):
        return int.from_bytes(inferior.read_memory(addr, 8), "little")

    single = ".asy_single" if arm else ".sy_single"
    shared = ".asy_go" if arm else ".sy_shared"
    first = value(f"(unsigned long)&'{single}'")
    other = value(f"(unsigned long)&'{shared}'")
    ins = gdb.newest_frame().architecture().disassemble(first, count=16)
    trap = next(i["addr"] for i in ins if i["asm"].split()[0] == ("svc" if arm else "syscall"))
    points = [gdb.Breakpoint(f"*{a}", internal=True) for a in (trap, other, resume)]
    put(g + 32, m)
    inferior.write_memory(g + 184, bytes(4))
    setword("rt_nlive", 1)
    for gs, ms in ((1, 1), (2, 1), (1, 2)):
        put(count, gs)
        setword("rt_mstarted", ms)
        put(m + 88, 73)
        put(m + 120, 0)
        setregister("x28" if arm else "r14", g)
        setregister("x8" if arm else "rax", 172 if arm else 39)
        setregister(sp, top)
        if arm:
            setregister("x30", resume)
        else:
            put(top, resume)
        setregister(pc, value("(unsigned long)&rt_syscall"))
        gdb.execute("continue", to_string=True)
        if gs > 1 or ms > 1:
            if value("$" + pc) != other:
                raise gdb.GdbError("single-owner syscall after a second G or M")
            continue
        if (value("$" + pc) != trap or get(m + 120) != 2 or get(m + 88) != 74 or
                get(g + 40) != value("$" + sp) or get(g + 48) != 0 or
                get(g + 56) != value("$x29" if arm else "$rbp")):
            raise gdb.GdbError("missing syscall generation, state or frame")
        gdb.execute("continue", to_string=True)
        if (value("$" + pc) != resume or get(m + 120) != 0 or get(m + 88) != 74 or
                value("$x0" if arm else "$rax") <= 0):
            raise gdb.GdbError("invalid single-owner return")
    for point in points:
        point.delete()
    for address, data in saved:
        inferior.write_memory(address, data)
    setword("rt_nlive", snapshot["rt_nlive"])
    setword("rt_mstarted", 1)
    for name, number in registers.items():
        setregister(name, number)
    gdb.write("first syscall publication, return and both exclusions passed\n")


first_syscall()


# Run the emitted monitor's delay selection on the boot thread, before
# sysmon starts. Give it its own frame and a fixed monotonic clock.
# Stop at the sleep or the poll, before either can change runtime state.
def monitor_delays():
    frame = (registers[sp] - 80) & ~15
    inferior = gdb.selected_inferior()
    scratch = inferior.read_memory(frame - 8, 88).tobytes()
    procs_before = word("rt_nproc")
    tick = value("(unsigned long)&'.sm_tick'")
    nap = gdb.Breakpoint("*'.sm_nanosleep'", internal=True)
    poll = gdb.Breakpoint("*'.sm_poll'", internal=True)
    clock = gdb.Breakpoint("*rt_now", internal=True)
    now = 100000000
    # Ps, foreground routines, completed short scans, deadline, requested
    # nanoseconds (zero for immediate poll), short scans after selection,
    # delay before it, the short naps owed to rt_pollhand before and after
    # (P917): one is paid only when it shortens the nap. Last, the looks
    # left for a routine that has not stopped yet (P924).
    later = now + 9000000
    for procs, live, scans, deadline, delay, after, last, owed, left, looks in (
            (1, 1, 0, 0, 20000, 1, 20000, 0, 0, 0), (1, 1, 1, 0, 980000, 50, 20000, 0, 0, 0),
            (1, 1, 39, 0, 220000, 50, 20000, 0, 0, 0), (2, 1, 1, 0, 20000, 2, 20000, 0, 0, 0),
            (1, 2, 1, 0, 20000, 2, 20000, 0, 0, 0), (2, 2, 49, 0, 20000, 50, 20000, 0, 0, 0),
            (1, 2, 50, 0, 40000, 50, 20000, 0, 0, 0), (1, 1, 1, now + 375, 375, 50, 20000, 0, 0, 0),
            (1, 1, 1, now, 0, 50, 20000, 0, 0, 0), (1, 1, 1, now - 1, 0, 50, 20000, 0, 0, 0),
            (2, 2, 50, 0, 10000000, 50, 5000000, 0, 0, 0), (2, 2, 50, 0, 640000, 50, 5000000, 16, 15, 0),
            (1, 1, 1, 0, 640000, 50, 20000, 1, 0, 0), (2, 2, 50, 0, 640000, 50, 320000, 3, 3, 0),
            (1, 1, 1, now + 375, 375, 50, 20000, 3, 3, 0), (2, 2, 50, later, 50000, 50, 5000000, 0, 0, 64),
            (1, 2, 50, later, 50000, 50, 5000000, 16, 16, 1), (1, 2, 1, later, 20000, 2, 20000, 0, 0, 9),
            (1, 2, 50, now + 375, 375, 50, 5000000, 0, 0, 9), (1, 2, 50, later, 9000000, 50, 5000000, 0, 0, 0)):
        setword("rt_nproc", procs)
        setword("rt_nlive", live)
        setword("rt_pollguard", owed)
        setword("rt_sysmonnext", 0)
        for offset, n in ((16, last), (24, scans), (32, deadline), (64, looks)):
            inferior.write_memory(frame + offset, n.to_bytes(8, "little"))
        setregister(sp, frame)
        setregister(pc, tick)
        gdb.execute("continue", to_string=True)
        if value("$" + pc) != value("(unsigned long)&rt_now"):
            raise gdb.GdbError("monitor did not read the clock")
        if arm:
            ret = value("$x30")
        else:
            ret = value("*(unsigned long*)$rsp")
            setregister(sp, frame)
        setregister("x0" if arm else "rax", now)
        setregister(pc, ret)
        gdb.execute("continue", to_string=True)
        stop = ".sm_nanosleep" if delay else ".sm_poll"
        if value("$" + pc) != value(f"(unsigned long)&'{stop}'"):
            raise gdb.GdbError(f"monitor failed to reach {stop}")
        actual = int.from_bytes(inferior.read_memory(frame + 8, 8), "little")
        count = int.from_bytes(inferior.read_memory(frame + 24, 8), "little")
        if (delay and actual != delay) or count != after:
            raise gdb.GdbError(f"monitor with {procs} P, {live} live, {scans} scans: "
                               f"nap {actual}, count {count}; expected {delay}, {after}")
        promise = now + delay + 250000 if delay else 0
        if word("rt_pollguard") != left or word("rt_sysmonnext") != promise:
            raise gdb.GdbError(f"monitor owes {word('rt_pollguard')} naps and promised "
                               f"{word('rt_sysmonnext')}; expected {left}, {promise}")
        if int.from_bytes(inferior.read_memory(frame + 64, 8), "little") != looks:
            raise gdb.GdbError("a nap changed the looks left")
    for point in (nap, poll, clock):
        point.delete()
    # After a scan: a whole one that found a routine that had to stop while
    # somebody waited gives 64 looks, another look takes one away, and none
    # is left when it found none. Without a scan nothing changes.
    done = gdb.Breakpoint("*'.sm_sleep'", internal=True)
    for scan, looks, found, left in ((0, 5, 0, 5), (1, 0, 1, 64), (1, 3, 1, 64), (1, 3, 0, 0),
                                     (2, 5, 1, 4), (2, 1, 1, 0), (2, 5, 0, 0)):
        for offset, n in ((40, scan), (64, looks), (72, found)):
            inferior.write_memory(frame + offset, n.to_bytes(8, "little"))
        setregister(sp, frame)
        setregister(pc, value("(unsigned long)&'.sm_scanned'"))
        gdb.execute("continue", to_string=True)
        if value("$" + pc) != value("(unsigned long)&'.sm_sleep'"):
            raise gdb.GdbError("monitor did not end its scan")
        actual = int.from_bytes(inferior.read_memory(frame + 64, 8), "little")
        if actual != left:
            raise gdb.GdbError(f"scan {scan} with {looks} looks left, found {found}: "
                               f"{actual}, expected {left}")
    done.delete()
    # Who waits for the P of an M (P924): a routine on the global queue, in
    # the runnext or the local queue of that P, or a timer due at the time
    # of the scan. Nobody does when the M has no P.
    m = value("(unsigned long)&rt_allm")
    p = int.from_bytes(inferior.read_memory(m + 8, 8), "little")
    if not p:
        raise gdb.GdbError("the boot thread has no P")
    kept = [(a, inferior.read_memory(a, n).tobytes()) for a, n in
            ((m + 8, 8), (p + 16, 16), (p + 2168, 8))]
    head = word("rt_ghead")
    back = gdb.Breakpoint(f"*{resume}", internal=True)
    for owner, queued, ring, following, due, waits in (
            (p, 0, (7, 7), 0, 2**64 - 1, 0), (p, 0, (7, 7), 0, now + 1, 0),
            (p, 0, (7, 7), 0, now, 1), (p, 0, (7, 7), 0, now - 5, 1),
            (p, 64, (7, 7), 0, 2**64 - 1, 1), (p, 0, (7, 7), 64, 2**64 - 1, 1),
            (p, 0, (2**32 - 1, 0), 0, 2**64 - 1, 1), (0, 64, (7, 8), 64, now, 0)):
        for address, data in ((m + 8, owner.to_bytes(8, "little")),
                              (p + 16, ring[0].to_bytes(4, "little") + ring[1].to_bytes(4, "little")),
                              (p + 24, following.to_bytes(8, "little")),
                              (p + 2168, due.to_bytes(8, "little")),
                              (frame + 8, now.to_bytes(8, "little"))):
            inferior.write_memory(address, data)
        setword("rt_ghead", queued)
        setregister("x1" if arm else "rbx", m)
        if arm:
            setregister("x30", resume)
            setregister(sp, frame)
        else:
            inferior.write_memory(frame - 8, resume.to_bytes(8, "little"))
            setregister(sp, frame - 8)
        setregister(pc, value("(unsigned long)&'.sm_waits'"))
        gdb.execute("continue", to_string=True)
        if value("$" + pc) != resume:
            raise gdb.GdbError("the monitor's question did not return")
        answer = value("$x10") if arm else 1 - (value("$eflags") >> 6 & 1)
        if answer != waits:
            raise gdb.GdbError(f"queued {queued}, ring {ring}, next {following}, due {due - now}: "
                               f"{answer} waits, expected {waits}")
    back.delete()
    setword("rt_ghead", head)
    for address, data in kept:
        inferior.write_memory(address, data)
    inferior.write_memory(frame - 8, scratch)
    setword("rt_nproc", procs_before)
    setword("rt_nlive", snapshot["rt_nlive"])
    setword("rt_pollguard", 0)
    setword("rt_sysmonnext", 0)
    for name, number in registers.items():
        setregister(name, number)
    gdb.write("monitor probe window, contention, preemption deadlines, owed naps, looks and waits passed\n")


monitor_delays()


# P830. A short sequence of calls on the only foreground routine must
# leave the monitor on its normal tick. Stop before either actual sleep.
# The same call seen twice should arm the note. A later syscall entering
# while the note is being published must make the recheck disarm it.
def monitor_syscalls():
    inferior = gdb.selected_inferior()
    top = (registers[sp] - 16) & ~15
    m = value("(unsigned long)&rt_allm")
    note = value("(unsigned long)&rt_sysmonnote")
    saved = [(a, inferior.read_memory(a, n).tobytes()) for a, n in
             ((top - 64, 64), (m + 88, 8), (m + 120, 8), (note, 4))]
    stops = [gdb.Breakpoint(f"*'.sm_{s}'", internal=True)
             for s in ("tick", "wait", "disarm")]

    def expect(destination):
        gdb.execute("continue", to_string=True)
        if value("$" + pc) != value(f"(unsigned long)&'.sm_{destination}'"):
            raise gdb.GdbError(f"unexpected sole-routine sleep decision, expected {destination}")

    setword("rt_msleep", 0)
    setword("rt_nlive", 1)
    inferior.write_memory(m + 120, (2).to_bytes(8, "little"))
    setregister(sp, top)
    setregister(pc, value("(unsigned long)&rt_sysmon"))
    sleep = value("(unsigned long)&'.sm_sleep'")
    for generation in (31, 32):
        inferior.write_memory(m + 88, generation.to_bytes(8, "little"))
        expect("tick")
        setregister(pc, sleep)
    expect("wait")
    if int.from_bytes(inferior.read_memory(note, 4), "little") != 2:
        raise gdb.GdbError("blocked sole routine did not arm its syscall note")
    # A worker returning before FUTEX_WAIT clears the note. The kernel
    # then returns EAGAIN. No P changed hands, so even this race must
    # leave the monitor's accumulated delay and scan count intact.
    delay = top - 64 + 16
    state = (320000).to_bytes(8, "little") + (50).to_bytes(8, "little")
    inferior.write_memory(delay, state)
    inferior.write_memory(note, bytes(4))
    poll = gdb.Breakpoint("*'.sm_poll'", internal=True)
    expect("poll")
    poll.delete()
    if inferior.read_memory(delay, len(state)).tobytes() != state:
        raise gdb.GdbError("sole routine return restarted the monitor's short scans")
    setregister(pc, sleep)
    check = gdb.Breakpoint("*'.sm_syscall'", internal=True)
    expect("syscall")
    check.delete()
    inferior.write_memory(m + 88, (33).to_bytes(8, "little"))
    expect("disarm")
    expect("tick")
    if int.from_bytes(inferior.read_memory(note, 4), "little"):
        raise gdb.GdbError("syscall note still armed after generation change")
    for point in stops:
        point.delete()
    for address, data in saved:
        inferior.write_memory(address, data)
    for name in ("rt_msleep", "rt_nlive"):
        setword(name, snapshot[name])
    for name, number in registers.items():
        setregister(name, number)
    gdb.write("sole routine syscall probes and generation recheck passed\n")


monitor_syscalls()

for spinning, wake in ((1, 0), (0, 1), (0, 0)):
    setword("rt_msleep", 0)
    setword("rt_nlive", 2)
    setword("rt_nspinning", spinning)
    setword("rt_wakesig", wake)
    if arm:
        setregister("x30", resume)
    else:
        setregister("rsp", registers[sp] - 8)
        gdb.execute(f"set *(unsigned long long*)$rsp = {resume}")
    setregister(pc, value("(unsigned long)&rt_msleepin"))
    returning = gdb.Breakpoint(f"*{resume}", internal=True)
    dying = gdb.Breakpoint("rt_diedeadlock", internal=True)
    returning.thread = dying.thread = gdb.selected_thread().global_num
    gdb.execute("continue")
    expected = returning if spinning or wake else dying
    if expected.hit_count != 1:
        raise gdb.GdbError(f"wrong last-sleeper result with spinning={spinning}, wake={wake}")
    returning.delete()
    dying.delete()
    for name, number in registers.items():
        setregister(name, number)

for name, number in snapshot.items():
    setword(name, number)
if saved_stack is not None:
    gdb.selected_inferior().write_memory(registers[sp] - 24, saved_stack)

entry = gdb.Breakpoint(".rk_attach", internal=True)
entry.condition = f"${fresh} == 0"
gdb.execute("continue")
if entry.hit_count != 1:
    raise gdb.GdbError("reused-M handoff was not reached")
entry.delete()
if not arm:
    gdb.execute("set scheduler-locking on")
# Advance through ownership transfer and publication, not through unlock.
for _ in range(40):
    instruction = gdb.selected_frame().architecture().disassemble(value("$" + pc), count=1)[0]
    if "rt_unlock" in instruction["asm"]:
        break
    gdb.execute("stepi", to_string=True)
else:
    raise gdb.GdbError("handoff publication did not reach unlock")
pending = word("rt_nspinning")
mark = value(f"*(long*)(${replacement} + 56)")
if pending < 1 or mark != 1:
    raise gdb.GdbError(f"published replacement is not counted: count={pending}, mark={mark}")

if not arm:
    gdb.execute("set scheduler-locking off")
# Under QEMU the program's exit ends the run, not a breakpoint at rt_exit
# (P348): QEMU's user-mode stub stops only the thread that stops
# (gdbstub/user.c, gdb_handlesig), the others run on, and a last stop in
# rt_exit, in whichever thread reached it, made gdb 18.1 crash or lose
# QEMU as the process ended under it, 3 runs of 1800 with four busy loops
# on one processor; gdb keeps the exit's status in $_exitcode. A native
# gdb stops every thread at a breakpoint (all-stop), so amd64 stops there.
if arm:
    gdb.execute("continue")
    code = gdb.parse_and_eval("$_exitcode")
    if code.type.code == gdb.TYPE_CODE_VOID or int(code) != 0:
        raise gdb.GdbError(f"handoff fixture did not finish successfully: {code}")
else:
    exiting = gdb.Breakpoint("rt_exit", internal=True)
    gdb.execute("continue")
    code = value("$rdi")
    if exiting.hit_count != 1 or code != 0:
        raise gdb.GdbError(f"handoff fixture did not finish successfully: {code}")
    exiting.delete()
    gdb.execute("detach")
gdb.write("pending syscall handoff and genuine deadlock passed\n")
