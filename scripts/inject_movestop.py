# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""gdb's half of scripts/check_movestop.py (P817): right after
testdata/movestop's Cooperative has written its request in the guard
word, and before the loop's first check reads it, the guard is set to
the stop's value, as sysmon, a stop of the world or rt_unlock's re-arm
write it without reading the word. From there the script counts the
stops rt_morestack serves (.ms_preempt) and the stack moves
(rt_newstack), and keeps what the record said at each.
Prints 'movestop: injected N, over G, stops S, moves M, stop first B,
pending at stop P, pending after move Q, exit E'."""

import gdb

gdb.execute("set pagination off")
gdb.execute("set confirm off")
arm = "aarch64" in gdb.execute("show architecture", to_string=True)
greg = "$x28" if arm else "$r14"
STOP = -1314


def lines(sym, count):
    out = []
    for line in gdb.execute("x/%di %s" % (count, sym), to_string=True).splitlines():
        head, _, text = line.replace("=>", "  ").partition(":")
        out.append((int(head.split()[0], 16), text))
    return out


def after_store():
    """The instruction after Cooperative's store of the guard word."""
    code = lines("Cooperative", 80)
    want = ("str", "x0", "[x28, #16]") if arm else ("mov", "%rax", "0x10(%r14)")
    for (_, text), (nxt, _) in zip(code, code[1:]):
        if all(p in text for p in want) and (arm or text.rstrip().endswith("0x10(%r14)")):
            return nxt
    raise gdb.GdbError("no guard store in Cooperative")


def word(address):
    return int(gdb.parse_and_eval("*(long*)%d" % address))


def byte(address):
    return int(gdb.parse_and_eval("*(unsigned char*)%d" % address))


state = {"g": 0, "injected": 0, "over": None, "stops": 0, "moves": 0, "first": None,
         "pending_stop": None, "pending_move": None, "exit": None}


class Inject(gdb.Breakpoint):
    def stop(self):
        g = int(gdb.parse_and_eval("(long)" + greg))
        state["g"] = g
        state["over"] = word(g + 16)
        gdb.execute("set *(long*)%d = %d" % (g + 16, STOP))
        state["injected"] += 1
        self.enabled = False
        served.enabled = True
        moved.enabled = True
        return False


class Served(gdb.Breakpoint):
    """.ms_preempt: the stop rt_morestack found in the guard."""

    def stop(self):
        if int(gdb.parse_and_eval("(long)" + greg)) != state["g"]:
            return False
        state["stops"] += 1
        if state["first"] is None:
            state["first"] = "stop"
            state["pending_stop"] = byte(state["g"] + 189)
        return False


class Moved(gdb.Breakpoint):
    """rt_newstack: a growth or a move of the routine's stack."""

    def stop(self):
        if int(gdb.parse_and_eval("(long)" + greg)) != state["g"]:
            return False
        state["moves"] += 1
        if state["first"] is None:
            state["first"] = "move"
        state["pending_move"] = byte(state["g"] + 189)
        return False


def exited(event):
    state["exit"] = getattr(event, "exit_code", 0)


gdb.events.exited.connect(exited)
Inject("*%d" % after_store(), internal=True)
served = Served("*%d" % lines("'.ms_preempt'", 1)[0][0], internal=True)
moved = Moved("*%d" % lines("rt_newstack", 1)[0][0], internal=True)
served.enabled = False
moved.enabled = False
gdb.execute("continue" if arm else "run")
print("movestop: injected %d, over %s, stops %d, moves %d, stop first %s, pending at stop %s, "
      "pending after move %s, exit %s" % (
          state["injected"], state["over"], state["stops"], state["moves"],
          state["first"] == "stop", state["pending_stop"], state["pending_move"], state["exit"]))
