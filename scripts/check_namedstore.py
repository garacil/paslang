#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Every statement that writes a named variable tells the collector when the variable is in an old place (P764).

A young collection reads the stacks, the globals and the pages of old
objects that the program's stores remembered. A store into an old place
that nothing remembers leaves a young value that only this place names,
and the collection frees it. The parser names the collector's routine
for an assignment it parses. Other statements write a variable with no
assignment in the source, or write it where the parser cannot see that
it goes to the heap, and these were machine stores up to 1.3.131:

  the element of a for over a slice, an array, a list or a json;
  the key and the value of a for over a map or a tree;
  the value of a TryGet of a map or a tree;
  New of a variable that a closure took;
  any assignment to a loop's variable that a closure keeps, which goes
  to the cell of the pass;
  any assignment, in a nested routine, to a var parameter of the
  routine around it.

P762 adds the assignment performed by a selected receive arm. P759 checks
both forms of ReadLn, including writes into a captured cell after it ages.

This script writes programs, one for each kind of value the collector
follows, where each statement writes a variable that is in turn a var
parameter, an outer routine's var parameter, a variable of a routine's
box (written by the routine, by a closure, by a nested routine), a kept
loop variable (written in the loop, by a closure, in the main block) and
a global. The place is made old by a full collection. Then, three times,
a young value is stored there and nowhere else, a young collection runs,
checked against a full trace (GcProbeAuditMinors), and the value is read
back. The case is printed before it runs: the last line of a program
that stops is the statement and the place.

A young collection reads every global, so a global loses nothing there;
its store is told for the pointer it erases, which a full collection
that marks beside the program must be given (docs/GC.md, 3.2). That is
read in the assembly: each such routine calls the collector's store
into a global.

usage: check_namedstore.py compiler build qemu...
"""

import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

compiler, build = sys.argv[1], Path(sys.argv[2])
qemu = sys.argv[3:]
if not qemu:
    raise SystemExit(__doc__)

# the kind: its type, how a value of a stamp is made, how the stamp is read back
KINDS = {
    "pointer": ("PNode", "New(Result); Result^.Value := Stamp;", "if V <> nil then Result := V^.Value;"),
    "string": ("string", "Result := IntToStr(Stamp) + 'x';",
               "if Length(V) > 1 then Result := StrToIntDef(Copy(V, 1, Length(V) - 1), -1);"),
    "slice": ("TInts", "Result := [Stamp, Stamp + 1];",
              "if (Length(V) = 2) and (V[1] = V[0] + 1) then Result := V[0];"),
    "object": ("TObj", "Result := TObj.Create; Result.Value := Stamp;", "if V <> nil then Result := V.Value;"),
    "record": ("TRec", "New(Result.Node); Result.Node^.Value := Stamp; Result.Title := IntToStr(Stamp) + 'x';",
               "if (V.Node <> nil) and (V.Title = IntToStr(V.Node^.Value) + 'x') then Result := V.Node^.Value;"),
    "pointers": ("TPRec", "New(Result.Node); Result.Node^.Value := Stamp; Result.N := Stamp;",
                 "if (V.Node <> nil) and (V.Node^.Value = V.N) then Result := V.N;"),
    "routine": ("TGet", "Result := function: Integer begin Result := Stamp; end;",
                "if Assigned(V) then Result := V();"),
    "json": ("json", "Result := JsonParse('[' + IntToStr(Stamp) + ']');", "if V <> nil then Result := V[0].AsInteger;"),
}
EVERY = tuple(KINDS)
KEYS = ("pointer", "string", "object")
# The statement: the variables it needs, its code with $ for the
# variable written, the kinds it takes, and whether the variable may be
# the kept one of a loop around it (a loop's own variable may not). The
# source of the value is cleared, so the variable alone names it.
# GLOBAL: the compiler itself stores it, and tells of a global too.
STATEMENTS = {
    "for in a slice": ("src: array of TVal;", "SetLength(src, 1); src[0] := Make(Stamp); for $ in src do Inc(N); "
                       "src[0] := Default(TVal);", EVERY, False),
    "for in an array": ("src: array[0..0] of TVal;", "src[0] := Make(Stamp); for $ in src do Inc(N); "
                        "src[0] := Default(TVal);", EVERY, False),
    "for in a list": ("", "for $ in [Make(Stamp)] do Inc(N);", ("pointer", "string", "slice", "object"), False),
    "for the value in a map": ("m: map[Integer] of TVal; k: Integer;", "New(m); m[1] := Make(Stamp); "
                               "for k, $ in m do Inc(N); Clear(m);", EVERY, False),
    "for the key in a map": ("m: map[TVal] of Integer;", "New(m); m[Make(Stamp)] := 1; for $ in m do Inc(N); "
                             "Clear(m);", KEYS, False),
    "for the key and value in a map": ("m: map[TVal] of Integer; k: Integer;", "New(m); m[Make(Stamp)] := 1; "
                                       "for $, k in m do Inc(N); Clear(m);", KEYS, False),
    "for the value in a tree": ("m: tree[Integer] of TVal; k: Integer;", "New(m); m[1] := Make(Stamp); "
                                "for k, $ in m do Inc(N); Clear(m);", EVERY, False),
    "for in a range of a tree": ("m: tree[Integer] of TVal; k: Integer;", "New(m); m[1] := Make(Stamp); "
                                 "for k, $ in m[0..5] do Inc(N); Clear(m);", EVERY, False),
    "for the key in a tree": ("m: tree[TVal] of Integer;", "New(m); m[Make(Stamp)] := 1; for $ in m do Inc(N); "
                              "Clear(m);", ("string",), False),
    "for in a json": ("d: json;", "d := JsonParse('[[' + IntToStr(Stamp) + ']]'); for $ in d do Inc(N); d := nil;",
                      ("json",), False),
    "for the name in a json": ("d: json;", "d := JsonParse('{\"' + IntToStr(Stamp) + 'x\":1}'); "
                               "for $ in d do Inc(N); d := nil;", ("string",), False),
    "for the name and value in a json": ("d, j: json;", "d := JsonParse('{\"' + IntToStr(Stamp) + 'x\":1}'); "
                                         "for $, j in d do Inc(N); d := nil; j := nil;", ("string",), False),
    "TryGet of a map": ("m: map[Integer] of TVal;", "New(m); m[1] := Make(Stamp); if TryGet(m, 1, $) then Inc(N); "
                        "Clear(m);", EVERY, True),
    "TryGet of a tree": ("m: tree[Integer] of TVal;", "New(m); m[1] := Make(Stamp); if TryGet(m, 1, $) then Inc(N); "
                         "Clear(m);", EVERY, True),
    "for in a json, decoded": ("d: json; k: Integer;", "d := JsonParse('[\"' + IntToStr(Stamp) + 'x\"]'); "
                               "for k, $ in d do Inc(N); d := nil;", ("string",), False),
    "PopLow of a tree": ("m: tree[Integer] of TVal; k: Integer;", "New(m); m[1] := Make(Stamp); "
                         "if PopLow(m, k, $) then Inc(N);", EVERY, True),
    "Pop of a heap": ("h: heap of TVal;", "New(h); Push(h, Make(Stamp)); if Pop(h, $) then Inc(N);", ("string",), True),
    "an assignment": ("", "$ := Make(Stamp);", EVERY, True),
    "a receive": ("c: chan of TVal;", "c := MakeChan(1); Send(c, Make(Stamp)); $ := Recv(c);", EVERY, True),
    "a select receive": ("c: chan of TVal;", "c := MakeChan(1); Send(c, Make(Stamp)); select Recv(c, $): ; end;", EVERY, True),
    "ReadLn": ("", "ReadLn($);", ("string",), True),
    "ReadLn with a line-feed flag": ("fed: Boolean;", "ReadLn($, fed); if not fed then Halt(4);", ("string",), True),
    "a call by reference": ("", "Fill($, Stamp);", EVERY, True),
    "New": ("", "New($); $^.Value := Stamp;", ("pointer",), True),
    "New of a field": ("", "$.Title := IntToStr(Stamp) + 'x'; New($.Node); $.Node^.Value := Stamp;", ("record",), True),
    "a with": ("", "with $ do begin Title := IntToStr(Stamp) + 'x'; Node := NewNode(Stamp); end;", ("record",), True),
    "SetLength": ("", "SetLength($, 0); SetLength($, 2); $[0] := Stamp; $[1] := Stamp + 1;", ("slice",), True),
    "Append": ("", "$ := nil; $ := Append($, Stamp); $ := Append($, Stamp + 1);", ("slice",), True),
    "an append to a string": ("", "$ := IntToStr(Stamp); $ := $ + 'x';", ("string",), True),
    "a character of a string": ("", "$ := IntToStr(Stamp) + 'y'; $[Length($)] := 'x';", ("string",), True),
}
GLOBAL = [s for s in STATEMENTS if s.startswith(("for", "TryGet")) and s != "for in a json, decoded"]
GLOBAL.append("a select receive")

HEAD = """program namedstore;
uses sysutils, pasheap, pasjson;
type
  PNode = ^TNode;
  TNode = record Next: PNode; Value: Integer; end;
  TPad = array[0..65535] of Byte;
  TInts = array of Integer;
  TObj = class Value: Integer; end;
  TRec = record Node: PNode; Title: string; end;
  TPRec = record Node: PNode; N, M: Integer; end;
  TGet = function: Integer;
  TPut = procedure(Stamp: Integer);
  TVal = {typ};
  {{ the object is a span of its own: no other store remembers its page }}
  THolder = class Pad: TPad; V: TVal; end;
var
  N: Integer;

function NewNode(Stamp: Integer): PNode;
begin New(Result); Result^.Value := Stamp; end;
function Make(Stamp: Integer): TVal;
begin {make} end;
function Said(V: TVal): Integer;
begin Result := -1; {said} end;
procedure Fill(var V: TVal; Stamp: Integer);
begin V := Make(Stamp); end;
{{ a full collection: what there is is old }}
procedure Age;
begin GcProbeMode(False); if GcCollect <> 1 then Halt(2); end;
{{ a young collection, and the value is still there }}
procedure Young;
begin GcProbeMode(True); if GcCollect <> 1 then Halt(2); end;
procedure Check(Want, Got: Integer);
begin
  if Want = Got then Exit;
  WriteLn('read back ', Got, ' for ', Want);
  Halt(3);
end;
"""
PLACES = {
    "a var parameter": """
procedure W{i}(var v: TVal; Stamp: Integer);
var {decl} q: Integer;
begin {code} end;
procedure C{i};
var h: THolder; r: Integer;
begin
  h := THolder.Create; Age;
  for r := 1001 to 1003 do begin W{i}(h.V, r); Young; Check(r, Said(h.V)); end;
end;
""",
    "an outer routine's var parameter": """
procedure W{i}(var v: TVal; Stamp: Integer);
  procedure Put;
  var {decl} q: Integer;
  begin {code} end;
begin Put; end;
procedure C{i};
var h: THolder; r: Integer;
begin
  h := THolder.Create; Age;
  for r := 1001 to 1003 do begin W{i}(h.V, r); Young; Check(r, Said(h.V)); end;
end;
""",
    "a box, by its routine": """
procedure C{i};
var v: TVal; pad: TPad; get: TGet; Stamp: Integer; {decl}
begin
  pad[0] := 0;
  get := function: Integer begin Result := Said(v) + pad[0]; end;
  Age;
  for Stamp := 1001 to 1003 do begin {code} Young; Check(Stamp, get()); end;
end;
""",
    "a box, by a closure": """
procedure C{i};
var v: TVal; pad: TPad; get: TGet; put: TPut; r: Integer;
begin
  pad[0] := 0;
  get := function: Integer begin Result := Said(v) + pad[0]; end;
  put := procedure(Stamp: Integer)
  var {decl} q: Integer;
  begin {code} end;
  Age;
  for r := 1001 to 1003 do begin put(r); Young; Check(r, get()); end;
end;
""",
    "a box, by a nested routine": """
procedure C{i};
var v: TVal; pad: TPad; get: TGet; r: Integer;
  procedure Put(Stamp: Integer);
  var {decl} q: Integer;
  begin {code} end;
begin
  pad[0] := 0;
  get := function: Integer begin Result := Said(v) + pad[0]; end;
  Age;
  for r := 1001 to 1003 do begin Put(r); Young; Check(r, get()); end;
end;
""",
    "a global": """
var gv{i}: TVal;
procedure W{i}(Stamp: Integer);
var {decl} q: Integer;
begin {code} end;
procedure C{i};
var r: Integer;
begin
  Age;
  for r := 1001 to 1003 do begin W{i}(r); Young; Check(r, Said(gv{i})); end;
end;
""",
    "a kept loop variable": """
procedure C{i};
var v: TVal; seeds: array[0..0] of TVal; get: TGet; Stamp: Integer; {decl}
begin
  seeds[0] := Make(1);
  for v in seeds do
  begin
    get := function: Integer begin Result := Said(v); end;
    Age;
    for Stamp := 1001 to 1003 do begin {code} Young; Check(Stamp, get()); end;
  end;
end;
""",
    "a kept loop variable, by a closure": """
procedure C{i};
var v: TVal; seeds: array[0..0] of TVal; get: TGet; put: TPut; r: Integer;
begin
  seeds[0] := Make(1);
  for v in seeds do
  begin
    get := function: Integer begin Result := Said(v); end;
    put := procedure(Stamp: Integer)
    var {decl} q: Integer;
    begin {code} end;
    Age;
    for r := 1001 to 1003 do begin put(r); Young; Check(r, get()); end;
  end;
end;
""",
    "a kept loop variable of the main block": None,
}


def program(kind):
    """The text of the kind's program, how many cases it runs, and the
    routines whose store into a global is read in the assembly."""
    typ, make, said = KINDS[kind]
    text = [HEAD.format(typ=typ, make=make, said=said)]
    main, told = [], []
    lines = bytearray()
    i = 0
    for name, (decl, code, kinds, kept) in STATEMENTS.items():
        if kind not in kinds:
            continue
        for place, body in PLACES.items():
            if "kept" in place and not kept:
                continue
            i += 1
            if name.startswith("ReadLn"):
                lines.extend(b"1001x\n1002x\n1003x\n")
            main.append(f"  WriteLn('{name}, {place}');".replace("outer routine's", "outer routine''s"))
            if body is None:
                mine = code.replace("$", f"mv{i}").replace("Stamp", "ms")
                for d in re.findall(r"(\w+(?:, \w+)*): [^;]+;", decl):
                    for one in d.split(", "):
                        mine = re.sub(rf"\b{one}\b", f"{one}{i}", mine)
                        decl = re.sub(rf"\b{one}\b(?=[,:])", f"{one}{i}", decl)
                text.append(f"var mv{i}: TVal; {decl}\n")
                main.append(f"  seeds[0] := Make(1); for mv{i} in seeds do begin get := function: Integer begin "
                            f"Result := Said(mv{i}); end; Age; for ms := 1001 to 1003 do begin {mine} Young; "
                            f"Check(ms, get()); end; end;")
                continue
            var = f"gv{i}" if place == "a global" else "v"
            text.append(body.format(i=i, decl=decl, code=code.replace("$", var)))
            main.append(f"  C{i};")
            if place == "a global" and name in GLOBAL and kind not in ("record", "pointers", "routine"):
                told.append((f"w{i}", name))
    text.append("var seeds: array[0..0] of TVal; get: TGet; ms: Integer;\nbegin\n"
                "  if not GcConfigure(-1, 0) then Halt(1);\n  GcProbeAuditMinors;\n")
    text += [line + "\n" for line in main]
    text.append("  WriteLn('ok');\nend.\n")
    return "".join(text), i, told, bytes(lines)


env = dict(os.environ, PASLANG_MAXPROCS="4")
for name in ("PASLANG_GC", "PASLANG_GCSTRESS", "PASLANG_GCPOISON", "PASLANG_GCAUDIT", "PASLANG_GCVERIFY",
             "PASLANG_GCWORKERS"):
    env.pop(name, None)
out = build / "namedstore"
out.mkdir(exist_ok=True)


def run(job):
    target, cpu, model, kind = job
    text, cases, told, lines_in = program(kind)
    source = out / f"{kind}-{target}-{cpu}.paslang"
    source.write_text(text)
    units = build if target == "amd64" else build / "a64"
    runner = [] if target == "amd64" else [*qemu, "-cpu", model]
    for inline in ("0", "40"):
        what = f"{kind}, {target}, {cpu}, -inline {inline}"
        binary = out / f"{kind}-{target}-{cpu}-{inline}"
        r = subprocess.run([compiler, "-target", target, "-cpu", cpu, "-inline", inline, "-Fu", str(units),
                            "-o", str(binary), str(source)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           timeout=300)
        if r.returncode != 0:
            return f"{what}: not compiled: {r.stdout.decode(errors='replace')[-400:]}", 0
        if inline == "0":
            # a routine's lines run to the next routine's label
            body = {}
            here = None
            for line in Path(f"{binary}.s").read_text().splitlines():
                m = re.match(r"(p_[\w.]+):", line)
                if m:
                    here = body.setdefault(m.group(1), [])
                elif here is not None:
                    here.append(line)
            for routine, name in told:
                lines = [b for k, b in body.items() if re.fullmatch(rf"p_f\.0_\d+_{routine}", k)]
                if len(lines) != 1:
                    return f"{what}: no routine {routine} in the assembly", 0
                if not any(re.search(r"\b(call|bl)\s.*gcprobeglobal", x) for x in lines[0]):
                    return f"{what}: {name} writes a global and does not tell the collector", 0
        r = subprocess.run([*runner, str(binary)], input=lines_in, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env,
                           timeout=600)
        said = r.stdout.decode(errors="replace").splitlines()
        if r.returncode != 0 or not said or said[-1] != "ok" or len(said) != cases + 1:
            named = [x for x in said if ", a" in x]
            return f"{what}: exit {r.returncode} in: {named[-1] if named else said[-3:]}: {said[-1:]}", 0
    return "", cases


jobs = [(target, cpu, model, kind) for target, cpu, model in
        (("amd64", "base", ""), ("amd64", "native", ""), ("arm64", "base", "cortex-a53"), ("arm64", "max", "max"))
        for kind in KINDS]
with ThreadPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
    results = list(pool.map(run, jobs))
bad = [text for text, _ in results if text]
for text in bad:
    print("check_namedstore:", text)
if bad:
    raise SystemExit(1)
print(f"ok named stores: {sum(n for _, n in results) // 4} statements and places on four processors")
