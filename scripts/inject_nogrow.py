# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""gdb's half of scripts/check_nogrow.py (P723). NOGROW_SITE names the
check of testdata/nogrow to work on: prologue (Framed's), loop (Polled's
loop head) or none. At the instruction that reads the guard word, the
first time the check has room enough, the script writes a stop's marker
in the word, so the check sends the routine to rt_morestack. With NOGROW_WITHDRAW=1 it puts the real guard back at the
call, before rt_morestack reads the word: the request is withdrawn.
It counts the stops rt_morestack serves (.ms_preempt) and the calls of
rt_newstack for that routine, and reads the stack's size before the call
and after it.
Prints 'nogrow: injected N, withdrawn W, stops S, grows G, before B,
after A, exit E'."""

import os

import gdb

gdb.execute("set pagination off")
gdb.execute("set confirm off")
arm = "aarch64" in gdb.execute("show architecture", to_string=True)
greg = "$x28" if arm else "$r14"
STOP = -1314
site = os.environ.get("NOGROW_SITE", "none")
withdraw = os.environ.get("NOGROW_WITHDRAW", "0") == "1"


def lines(sym, count):
    out = []
    for line in gdb.execute("x/%di %s" % (count, sym), to_string=True).splitlines():
        head, _, text = line.replace("=>", "  ").partition(":")
        out.append((int(head.split()[0], 16), text))
    return out


def target(text):
    """The address a branch instruction names."""
    for part in text.replace(",", " ").split():
        if part.startswith("0x"):
            return int(part, 16)
    raise gdb.GdbError("no target in " + text)


def find_site(sym, last):
    """(the read of the guard word, the call of rt_morestack, the
    instruction after the call, whether the check compares the stack
    pointer itself) of sym's first check, its prologue's, or of its last,
    a loop head's. A promoted loop's poll compares the stack pointer and
    keeps its call out of line; any other check compares r11 or x9 and
    calls right after its branch."""
    code = lines(sym, 400)
    found = []
    for i, (address, text) in enumerate(code):
        if "ret" in text.split():
            break
        if arm:
            if "x10, [x28, #16]" not in text or "ldr" not in text:
                continue
            compare = code[i + 1][1]
            if "cmp" not in compare:
                continue
            poll = "sp, x10" in compare
        else:
            if "cmp" not in text or "0x10(%r14)" not in text:
                continue
            poll = text.rstrip().endswith("%rsp")
        branch = i + 2 if arm else i + 1
        start = target(code[branch][1]) if poll else code[branch + 1][0]
        tail = lines("%d" % start, 40)
        for (at, body), (nxt, _) in zip(tail, tail[1:]):
            if "rt_morestack" in body and ("call" in body or "bl" in body.split()):
                found.append((address, at, nxt, poll))
                break
        else:
            raise gdb.GdbError("no call of rt_morestack after a check of " + sym)
    if len(found) < (2 if last else 1):
        raise gdb.GdbError("no such check in " + sym)
    return found[-1] if last else found[0]


def word(address):
    return int(gdb.parse_and_eval("*(long*)%d" % address))


def unsigned(value):
    if isinstance(value, str):
        value = int(gdb.parse_and_eval("(long)" + value))
    return value & 0xFFFFFFFFFFFFFFFF


def size(g):
    return word(g + 8) - word(g)


state = {"g": 0, "injected": 0, "withdrawn": 0, "stops": 0, "grows": 0,
         "before": None, "after": None, "exit": None}


def mine():
    return int(gdb.parse_and_eval("(long)" + greg)) == state["g"]


class Inject(gdb.Breakpoint):
    def stop(self):
        g = int(gdb.parse_and_eval("(long)" + greg))
        # Only a check with room enough: a short one grows by right.
        if poll:
            fits = unsigned("$sp") > unsigned(word(g + 24))
        else:
            fits = unsigned("$x9" if arm else "$r11") >= unsigned(word(g + 24))
        if not fits:
            return False
        state["g"] = g
        gdb.execute("set *(long*)%d = %d" % (g + 16, STOP))
        state["injected"] += 1
        self.enabled = False
        called.enabled = True
        return False


class Called(gdb.Breakpoint):
    """The call of rt_morestack the marker sent the routine to."""

    def stop(self):
        if not mine():
            return False
        g = state["g"]
        state["before"] = size(g)
        if withdraw:
            if word(g + 16) != STOP:
                raise gdb.GdbError("the marker left the guard before the call")
            gdb.execute("set *(long*)%d = %d" % (g + 16, word(g + 24)))
            state["withdrawn"] += 1
        self.enabled = False
        served.enabled = True
        grown.enabled = True
        back.enabled = True
        return False


class Served(gdb.Breakpoint):
    def stop(self):
        if mine():
            state["stops"] += 1
        return False


class Grown(gdb.Breakpoint):
    def stop(self):
        if site == "none" and state["g"] == 0:
            state["g"] = int(gdb.parse_and_eval("(long)" + greg))
            state["before"] = size(state["g"])
        if mine():
            state["grows"] += 1
        return False


class Back(gdb.Breakpoint):
    """Back from rt_morestack at the site."""

    def stop(self):
        if mine():
            state["after"] = size(state["g"])
            self.enabled = False
            served.enabled = False
            grown.enabled = False
        return False


class Ended(gdb.Breakpoint):
    """The deepest call of Rec: the stack as the growths left it."""

    def stop(self):
        if state["g"] and mine():
            state["after"] = size(state["g"])
        return False


def exited(event):
    state["exit"] = getattr(event, "exit_code", 0)


gdb.events.exited.connect(exited)
served = Served("*%d" % lines("'.ms_preempt'", 1)[0][0], internal=True)
grown = Grown("*%d" % lines("rt_newstack", 1)[0][0], internal=True)
if site == "none":
    Ended("Mix", internal=True)
else:
    load, call, after, poll = find_site("Framed" if site == "prologue" else "Polled", site == "loop")
    Inject("*%d" % load, internal=True)
    called = Called("*%d" % call, internal=True)
    back = Back("*%d" % after, internal=True)
    called.enabled = False
    back.enabled = False
    served.enabled = False
    grown.enabled = False
gdb.execute("continue" if arm else "run")
print("nogrow: injected %d, withdrawn %d, stops %d, grows %d, before %s, after %s, exit %s" % (
    state["injected"], state["withdrawn"], state["stops"], state["grows"],
    state["before"], state["after"], state["exit"]))
