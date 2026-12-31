# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""gdb's half of scripts/check_resumestop.py (P913, P914), on amd64:
what rt_lock and rt_unlock record of the global lock, in line.

Every build keeps the holder in rt_glocksite. At .gp_tail the
rt_globput of the first yield holds the lock and rt_glocksite is its
caller; at the entry of the next rt_yield the lock is free and
rt_glocksite is 0.

A -debug build (RESUMESTOP_RING=1) also writes the diagnostic ring of
the last 64 operations. Held, the last entry is the lock of
rt_globput. Free, the last two entries are a lock and its unlock by
one routine on one thread, both from the program's code. Any other
build leaves the ring and its sequence word untouched (P914).
Prints 'resumestop: ring R, exit E'."""

import os

import gdb

RING = os.environ.get("RESUMESTOP_RING") == "1"

gdb.execute("set pagination off")
gdb.execute("set confirm off")


def value(expression):
    return int(gdb.parse_and_eval(expression))


def word(where):
    return value("*(long*)(%d)" % where)


def entry(back):
    """The ring's entry back operations ago: op, caller, G, M."""
    at = value("(long)&rt_glockring") + ((word(value("(long)&rt_glockseq")) - back) & 63) * 32
    return [word(at + 8 * k) for k in range(4)]


def owner(pc):
    """The symbol an address of the code belongs to, or ''."""
    text = gdb.execute("info symbol %d" % pc, to_string=True)
    return text.split()[0] if "in section .text" in text else ""


def site():
    return word(value("(long)&rt_glocksite"))


state = {"ring": "unread", "exit": None}


def sequence():
    return word(value("(long)&rt_glockseq"))


def ring_free():
    if site() != 0:
        return "site %d with the lock free" % site()
    if not RING:
        if sequence() != 0 or any(entry(back) != [0, 0, 0, 0] for back in range(64)):
            return "the ring is written outside -debug, sequence %d" % sequence()
        return "ok"
    lock, unlock = entry(2), entry(1)
    if word(value("(long)&rt_glockseq")) < 2 or lock[0] != 1 or unlock[0] != 2:
        return "operations %r %r" % (lock, unlock)
    if lock[2:] != unlock[2:]:
        return "holder %r %r" % (lock, unlock)
    if not owner(lock[1]) or not owner(unlock[1]):
        return "callers %r %r" % (lock, unlock)
    return "ok"


class Yield(gdb.Breakpoint):
    def stop(self):
        if state["ring"] == "unread":
            state["ring"] = "first"
            held.enabled = True
        elif state["ring"] == "held":
            self.enabled = False
            state["ring"] = ring_free()
        return False


class Held(gdb.Breakpoint):
    def stop(self):
        self.enabled = False
        last = entry(1)
        if owner(site()) != "rt_globput":
            state["ring"] = "held by %r, site %d" % (owner(site()), site())
        elif RING and (last[0] != 1 or site() != last[1]):
            state["ring"] = "held %r site %d" % (last, site())
        else:
            state["ring"] = "held"
        return False


def exited(event):
    state["exit"] = getattr(event, "exit_code", 0)


gdb.events.exited.connect(exited)
Yield("*%d" % value("(long)&rt_yield"), internal=True)
held = Held("*%d" % value("(long)&'.gp_tail'"), internal=True)
held.enabled = False
gdb.execute("run")
print("resumestop: ring %s, exit %s" % (state["ring"], state["exit"]))
