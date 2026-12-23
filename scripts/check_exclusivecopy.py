# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check descriptor lifetimes, actual buffer reuse and escape bailouts."""
import os
from pathlib import Path
import subprocess
import sys

compiler, build, arm_units, qemu = map(Path, sys.argv[1:])
fixture = Path("scripts/bench/readplace/lifetime/lifetime.paslang").read_text()


def replace(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f"expected exactly one occurrence of {old!r}")
    return source.replace(old, new)


def interval(source, width="Width", warm_batch=2):
    source = replace(source, "sum, score: Integer;", "sum, score, start, warm, cycles: Integer;")
    source = replace(source, "  sum := 0;", """  sum := 0;
  GcCollect;
  cycles := HeapStat(0);
  start := HeapStat(7);
  warm := start;""")
    fill = f"    for i := 0 to {width} - 1 do\n    begin\n      n := Length(templates[current]);"
    source = replace(source, fill, f"    if batch = {warm_batch} then warm := HeapStat(7);\n" + fill)
    return replace(source, "  Result := sum;", """  if HeapStat(0) <> cycles then Halt(20);
  WriteLn(HeapStat(7) - start, ' ', HeapStat(7) - warm);
  Result := sum;""")


def escaped(source, after=False):
    source = replace(source, "function Run", "var observed: ^Char;\n\nfunction Run")
    store = "      retained[(batch * Width + i) mod Length(retained)] := rows[i];"
    publish = "      if (batch = 0) and (i = 0) then observed := @rows[i][537];"
    source = replace(source, store, "\n".join((store, publish) if after else (publish, store)))
    return replace(source, "  Result := sum;", """  GcCollect;
  if observed^ <> 'A' then Halt(21);
  observed := nil;
  Result := sum;""")


def check_target(target, units, runner):
    out = build / f"exclusivecopy-{target}"
    out.mkdir(exist_ok=True, parents=True)
    env = dict(os.environ, PASLANG_MAXPROCS="1", PASLANG_GC="1000000",
               PASLANG_GCVERIFY="1", PASLANG_GCPOISON="1")

    def program(name, source, checked=True):
        path = out / (name + ".paslang")
        path.write_text(source)
        exe = out / name
        subprocess.run([compiler.resolve(), "-target", target, "-cpu", "base", *(["-checkptr"] if checked else []),
                        "-Fu", units.resolve(), "-o", exe, path], check=True)
        return exe

    def execute(exe, *args, processors=1):
        return subprocess.check_output([*runner, exe, *args], env=dict(env, PASLANG_MAXPROCS=str(processors)),
                                       text=True, timeout=90).splitlines()

    local = program("local", Path("testdata/exclusivecopy.paslang").read_text())
    if execute(local) != ["ok exclusivecopy"]:
        raise ValueError(f"{target}: local replacement")

    # P831. Each slot is read by value, then refilled in the next batch.
    # A shared template in another arm is safe only with a fixed selector.
    copies = Path("scripts/bench/readplace/copies/copies.paslang").read_text()
    direct = interval(copies, "BatchSize", 1)
    # An unrelated statement between filling and scoring is harmless.
    score_loop = "    for i := 0 to BatchSize - 1 do\n    begin\n      n := Length(rows[i]);"
    separated = replace(direct, score_loop, "    if HeapStat(0) <> cycles then Halt(50);\n" + score_loop)
    private = program("private", separated)
    for shape, expected in (("long", "4096 1559740608"), ("short", "4096 1963939008")):
        for mode in ("fresh", "alias", "reuse"):
            stats, result = execute(private, mode, "64", shape)
            charged, warm = map(int, stats.split())
            if result != expected or warm or (mode == "fresh" and not 0 < charged < 1_000_000):
                raise ValueError(f"{target} {mode}/{shape}: {stats}, {result}")

    # A shorter count, a clipped count and single-byte results must all
    # retain Copy semantics, also for a loop without a case statement.
    begin = copies.index("      case Mode of")
    end = copies.index("      Inc(current);", begin)
    varying = copies[:begin] + """      case batch of
        0, 1: n := 1;
        2: Inc(n);
        3: Dec(n);
      end;
      rows[i] := Copy(templates[current], 1, n);
""" + copies[end:]
    expected = 0
    sizes = [4095, 4096, 8191, 8192, 16387, 65539, 17, 197]
    for i in range(256):
        length = 1 if i < 128 else sizes[i % 8] - int(i >= 192)
        expected = (expected * 31 + length * 257 + (65 + i % 26) * 25) & 0x7fffffff
    if execute(program("varying", varying), "fresh", "4", "long") != [f"256 {expected}"]:
        raise ValueError(f"{target}: variable count or clipped copy")

    switched = replace(direct, "    if batch = 1", "    Mode := batch mod 2;\n    if batch = 1")
    stats, result = execute(program("switch", switched), "fresh", "64", "long")
    if result != "4096 1559740608" or int(stats.split()[1]) < 20_000_000:
        raise ValueError(f"{target}: alias followed by Copy reused a shared slot")

    # An interior character's address must still point into the old copy.
    # Even a writable pointer cannot change the template or a later row.
    keep = replace(copies, "function Run", "var old: ^Char;\nfunction Run")
    keep = replace(keep, "      Inc(current);",
                   "      if (batch = 0) and (i = 0) then old := @rows[i][2];\n      Inc(current);")
    keep = replace(keep, "  Result := sum;", """  GcCollect;
  if old^ <> 'A' then Halt(51);
  old^ := '!';
  if (templates[0][2] <> 'A') or (rows[0][2] <> 'C') then Halt(52);
  Result := sum;""")
    if execute(program("keep-byte", keep), "fresh", "64", "long") != ["4096 1559740608"]:
        raise ValueError(f"{target}: published character overwritten")

    # P865. Pointer checking retains the ordinary heap objects. Check
    # the private mapping separately, including the compiler's proof,
    # even where the host declines transparent huge pages.
    def batch_program(name, text, optimized=True, checked=False):
        exe = program("batch-" + name, text, checked=checked)
        symbols = subprocess.check_output(["nm", exe], text=True)
        if ("p_f.7_pasheap9_batchfill" in symbols) != optimized:
            raise ValueError(f"{target} {name}: wrong batch allocation path")
        return exe

    batch = batch_program("copies", copies)
    for mode in ("fresh", "alias", "reuse"):
        for shape, checksum in (("long", "4096 1559740608"), ("short", "4096 1963939008")):
            if execute(batch, mode, "64", shape) != [checksum]:
                raise ValueError(f"{target} {mode}/{shape}: changing backing altered the checksum")
    batch_program("checked", copies, False, checked=True)
    # A read-only second array may borrow the templates, even without
    # a resize arm. Keep the references valid across GC. Let a saved
    # descriptor or byte escape only through ordinary heap allocation.
    alias = copies[:begin] + "      rows[i] := templates[current];\n" + copies[end:]
    alias = replace(alias, score_loop, "    if batch = 1 then GcCollect;\n" + score_loop)
    selected = copies[:copies.index("        Reuse:")] + "      end;\n" + copies[end:]
    for name, source in (("reference", alias), ("case-reference", selected)):
        exe = batch_program(name, source)
        if execute(exe, "alias", "64", "long") != ["4096 1559740608"]:
            raise ValueError(f"{target}: borrowed string lifetime")
    batch_program("reference-checked", alias, False, checked=True)
    visible = replace(alias, "function Run", "var shared: string;\nfunction Run")
    visible = replace(visible, "      Inc(current);", "      shared := rows[i];\n      Inc(current);")
    visible = replace(visible, "end.\n", """  GcCollect;
  if (Length(shared) <> 197) or (shared[197] <> 'N') then Halt(73);
end.
""")
    # The final index is 4095 mod 104 = 39, and 39 mod 26 = 13.
    if execute(batch_program("reference-escape", visible, False), "alias", "64", "long") != ["4096 1559740608"]:
        raise ValueError(f"{target}: escaped reference")
    published = replace(alias, "function Run", "var ref: ^Char;\nfunction Run")
    published = replace(published, "      Inc(current);", "      ref := @rows[i][1];\n      Inc(current);")
    batch_program("reference-address", published, False)

    batch_program("changed", switched, False)
    batch_program("address", keep, False)
    saved = replace(copies, "function Run", "var keep: string;\nfunction Run")
    saved = replace(saved, "      Inc(current);", "      keep := templates[current];\n      Inc(current);")
    batch_program("saved", saved, False)
    skip = replace(copies, "    templates[i] :=", "    if i = 3 then Continue;\n    templates[i] :=")
    batch_program("skip", skip, False)

    # A direct loop without a case. Change the length in both directions,
    # grow the pasroutine stack and collect while both arrays are alive.
    # A second activation must start with empty rows, even after unwinding.
    live = """program live;
uses sysutils;
var done: chan of Integer; peak: Integer;
procedure Grow(n: Integer);
var bytes: array[0..8191] of Byte;
begin
  bytes[n] := Byte(n);
  if n > 0 then Grow(n-1) else GcCollect;
  if bytes[n] <> n then Halt(31);
end;
procedure Work(fail: Boolean);
var
  texts: array[0..31] of string;
  buffers: array[0..23] of string;
  i, j, k, n, expected, actual: Integer;
begin
  for i := 0 to 31 do
  begin
    n := 40001 + (i mod 3) * 4096;
    texts[i] := StringOfChar(Chr(65 + i), n);
  end;
  peak := HeapStat(3);
  for k := 0 to 3 do
  begin
    for i := 0 to 23 do
    begin
      j := (i + k) mod 32;
      n := Length(texts[j]);
      if Length(buffers[i]) <> n then SetLength(buffers[i], n);
      Move(texts[j][1], buffers[i][1], n);
    end;
    Grow(6);
    if fail then raise Exception.Create('batch');
    for i := 0 to 23 do
    begin
      expected := 65 + i + k;
      n := Length(buffers[i]);
      actual := Ord(buffers[i][1]) + Ord(buffers[i][n]);
      if (n <> 40001 + ((i + k) mod 3) * 4096) or (actual <> 2 * expected) then Halt(32);
    end;
  end;
end;
procedure Worker;
var before: Integer; caught: Boolean;
begin
  before := HeapStat(3);
  caught := False;
  try Work(True);
  except
    on e: Exception do caught := e.Message = 'batch';
  end;
  if not caught or (HeapStat(3) <> before) then Halt(33);
  Work(False);
  if (HeapStat(3) <> before) or (HeapCheck <> 0) then Halt(34);
  Send(done, peak - before);
end;
begin
  done := MakeChan();
  pas Worker;
  WriteLn(Recv(done));
end.
"""
    live_exe = batch_program("live", live)
    for processors in (1, 2):
        charge = int(execute(live_exe, processors=processors)[0])
        if charge not in (0, 2097152):
            raise ValueError(f"{target}: unexpected mapping size {charge}")

    # P835. The retained array can grow after the template pass. Keep
    # its original storage decision through both normal and exceptional
    # exits. Exercise clipping and the zero and one character paths too.
    ring = """program ring;
uses sysutils;
procedure Work(fail: Boolean);
var
  texts: array[0..25] of string;
  rows: array[0..7] of string;
  kept: array of string;
  i, k, j, n, sum: Integer;
begin
  SetLength(kept, 8);
  for i := 0 to High(texts) do
    texts[i] := StringOfChar(Chr(65 + i), 65539);
  sum := 0;
  j := 0;
  for k := 0 to 2 do
  begin
    if k = 1 then SetLength(kept, 24);
    for i := 0 to 7 do
    begin
      n := 65539;
      if j < 3 then n := j - 1;
      if j = 3 then n := 70000;
      rows[i] := Copy(texts[j], 1, n);
      Inc(j);
    end;
    for i := 0 to 7 do
    begin
      kept[k * 8 + i] := rows[i];
      sum := sum + Length(rows[i]);
    end;
    GcCollect;
  end;
  if (sum <> 21 * 65539 + 1) or (Length(kept[0]) <> 0) or
    (Length(kept[1]) <> 0) or (Length(kept[2]) <> 1) or
    (kept[2][1] <> 'C') then Halt(61);
  for i := 3 to 23 do
    if (Length(kept[i]) <> 65539) or (Ord(kept[i][65539]) <> 65 + i) then Halt(62);
  if fail then raise Exception.Create('ring');
end;
var before: Integer;
begin
  before := HeapStat(3);
  try
    Work(True);
    Halt(63);
  except
    on e: Exception do if e.Message <> 'ring' then Halt(64);
  end;
  if HeapStat(3) <> before then Halt(65);
  Work(False);
  if (HeapStat(3) <> before) or (HeapCheck <> 0) then Halt(66);
  WriteLn('ok');
end.
"""
    if execute(batch_program("grow-ring", ring)) != ["ok"]:
        raise ValueError(f"{target} failed to release retained copies")
    # P836. The full estimate exceeds one PMD. Exercise release on
    # both exits and fallback when an oversized retention hint would
    # exceed the mapping cap. Only 24 actual copies are ever required.
    for slots, name in ((24, "full"), (1024, "over-cap")):
        large = replace(ring, "  SetLength(kept, 8);", f"  SetLength(kept, {slots});")
        large = replace(large, "    if k = 1 then SetLength(kept, 24);", "")
        large = replace(large, "j, n, sum: Integer;", "j, n, sum, start: Integer;")
        # A declined plan can grow the ordinary heap in MapStep units.
        # Check its allocation counter separately from the mapped bytes.
        counter = 3 if slots == 24 else 7
        large = replace(large, "  for i := 0 to High(texts)", f"""  start := HeapStat({counter});
  for i := 0 to High(texts)""")
        test = "<> 4194304" if slots == 24 else "< 26 * 65539"
        large = replace(large, "  sum := 0;", f"""  if HeapStat({counter}) - start {test} then Halt(67);
  sum := 0;""")
        if slots == 1024:
            large = replace(large, "  if HeapStat(3) <> before then Halt(65);", "")
            large = replace(large, "(HeapStat(3) <> before) or ", "")
        if execute(batch_program(name, large)) != ["ok"]:
            raise ValueError(f"{target}: retained copy lifetime for {slots} slots")

    batch_program("checked-ring", ring, False, checked=True)
    keep_text = replace(ring, "procedure Work", "var saved: string;\nprocedure Work")
    keep_text = replace(keep_text, "  sum := 0;", "  saved := texts[0];\n  sum := 0;")
    batch_program("saved-template", keep_text, False)

    # A writable address taken after the transfer detaches the row.
    # Both pointers into it must outlive the private mapping. A pointer
    # published before the store may still name the retained bytes.
    batch_program("before-transfer", escaped(fixture), False)
    escape = Path("scripts/bench/readplace/lifetime/escape/escape.paslang").read_text()
    batch_program("checked-address", escape, False, checked=True)
    persistent = replace(escape, "var saved: ^Char;", """var saved, next, other: ^Char;
procedure Grow(n: Integer);
var bytes: array[0..8191] of Byte;
begin
  bytes[n] := Byte(n);
  if n > 0 then Grow(n-1) else GcCollect;
  if bytes[n] <> n then Halt(80);
end;""")
    persistent = replace(persistent, "      score :=", """      if (batch = 0) and (i = 0) then next := @rows[i][2 + n div 2];
      if (batch = 1) and (i = 5) then other := @rows[i][n];
      score :=""")
    persistent = replace(persistent, "  if saved^ <> 'A'", """  Grow(7);
  if (next^ <> 'A') or (other^ <> 'R') then Halt(81);
  next^ := '?';
  if (Integer(next) <> Integer(saved) + 1) or (next^ <> '?') then Halt(82);
  if KeepAll and (retained[0][2049] <> 'A') then Halt(83);
  if saved^ <> 'A'""")
    persistent = replace(persistent, " = 'all'));", """ = 'all'));
  Grow(7);
  if (saved^ <> 'A') or (next^ <> '?') or (other^ <> 'R') then Halt(84);
  saved^ := '!';
  if saved^ <> '!' then Halt(85);""")
    for name, text in [('address-after', escape), ('surviving-addresses', persistent)]:
        exe = batch_program(name, text)
        for mode, value in [('ring', '4096 125195137'), ('all', '4096 1868705985')]:
            if execute(exe, mode) != [value]:
                raise ValueError(f"{target}: {name} lost an interior pointer in {mode}")


    measured = program("measured", interval(fixture))
    pointers = [program(name, escaped(interval(fixture), after))
                for name, after in (("before-store", False), ("after-store", True))]
    for mode, checksum in (("ring", "4096 1389511872"), ("all", "4096 2069217152")):
        stats, result = execute(measured, mode)
        total, warm = map(int, stats.split())
        if result != checksum:
            raise ValueError(f"{target} {mode}: retained value")
        for pointer in pointers:
            counters, value = execute(pointer, mode)
            charged, _ = map(int, counters.split())
            if value != checksum or (mode == "ring" and not 0 < charged < 3_000_000):
                raise ValueError(f"{target} {pointer.name}/{mode}: {counters}, {value}")
        if mode == "ring" and not (0 < total < 3_000_000 and warm == 0):
            raise ValueError(f"{target} ring: expected reuse after two batches, got {stats}")
        if mode == "all" and not (total >= 54_637_568 and warm >= 50_000_000):
            raise ValueError(f"{target} all: missing retained allocations, got {stats}")

    # The final row remains observable after the paired passes.
    outside = replace(fixture, "  Result := sum;", """  if rows[Width - 1][1] <> 'N' then Halt(22);
  Result := sum;""")
    last = program("last", outside)
    if execute(last, "ring") != ["4096 1389511872"]:
        raise ValueError(f"{target}: a row read after the outer loop")
    # Multiple rows may displace the same retained slot within one pass.
    collision = replace(fixture, "else SetLength(retained, Width);", "else SetLength(retained, Width div 2);")
    values = [(sizes[i % 8], 65 + i % 26) for i in range(4096)]
    total = 0
    for length, byte in values:
        total = (total * 31 + 257 * length + 25 * byte) & 0x7fffffff
    final = values[-32:]
    for i in range(4096):
        length, byte = final[i % 32]
        total = (total * 31 + length + byte) & 0x7fffffff
    if execute(program("collision", collision), "ring") != [f"4096 {total}"]:
        raise ValueError(f"{target}: repeated retained index")

    # A stable selector can confine ownership to one arm. Changing it
    # after a batch must preserve values still visible through other arms.
    guarded = replace(interval(fixture), "Run(KeepAll: Boolean)", "Run(KeepAll: Boolean; Mode: Integer)")
    guarded = replace(guarded, "Run(ParamStr(1) = 'all')", "Run(ParamStr(1) = 'all', 0)")
    guarded = replace(guarded, "      rows[i] := Copy(templates[current], 1, n);", """      case Mode of
        0: rows[i] := Copy(templates[current], 1, n);
        else rows[i] := templates[current];
      end;""")
    stable = program("stable", guarded)
    if execute(stable, "ring")[0].split()[1] != "0":
        raise ValueError(f"{target}: private case arm")
    mutable = replace(guarded, "    if batch = 2", "    Mode := batch mod 2;\n    if batch = 2")
    stats, result = execute(program("mutable", mutable), "ring")
    if result != "4096 1389511872" or int(stats.split()[1]) < 20_000_000:
        raise ValueError(f"{target}: changing ownership mode")
    # Inlining the index expression in the transfer must not rewrite the
    # fallback's separate copy of the expression to a stale temporary.
    stepped = replace(guarded, "function Run", """var visits: Integer;
function IndexAt(ix, limit: Integer): Integer;
begin
  visits := (visits * 11 + ix + 3) and $7fffffff;
  Result := ix mod limit;
end;

function Run""")
    stepped = replace(stepped, "retained[(batch * Width + i) mod", "retained[IndexAt(batch * Width + i, Batches * Width) mod")
    stepped = replace(stepped, "Run(ParamStr(1) = 'all', 0)", "Run(ParamStr(1) = 'all', Ord(ParamStr(2) = 'alias'))")
    stepped = replace(stepped, "  Result := sum;", "  WriteLn(visits);\n  Result := sum;")
    expected = 0
    for i in range(4096):
        expected = (expected * 11 + i + 3) & 0x7fffffff
    effect = program("effect", stepped)
    for mode in ("fresh", "alias"):
        if execute(effect, "ring", mode)[1:] != [str(expected), "4096 1389511872"]:
            raise ValueError(f"{target} {mode}: retained index evaluation")
    # The callback publishes the current row through a channel. Mutations
    # after collection distinguish addresses taken before and after the store.
    mixed = program("mixed", Path("testdata/mixedcopy.paslang").read_text())
    for hold in ("ring", "all"):
        for mode in ("fresh", "alias"):
            for worker in ("alone", "threaded"):
                stats, checksum = execute(mixed, hold, mode, worker, processors=2 if worker == "threaded" else 1)
                charged, cycles = map(int, stats.split())
                valid_cycles = cycles >= 2 if worker == "threaded" else cycles == 0
                if checksum != "2051610464" or not valid_cycles:
                    raise ValueError(f"{target} {hold}/{mode}/{worker}: {stats}, {checksum}")
                if mode == "fresh" and hold == "all":
                    if charged < 8 * 24 * 8191:
                        raise ValueError(f"{target}: missing live copies, {charged} bytes")
                elif charged >= 400_000:
                    raise ValueError(f"{target} {hold}/{mode}: repeated private allocation, {charged} bytes")

    # An address from the next row is already published by the time that
    # row reaches its own transfer. Later writes target the original owner.
    cross = replace(escaped(fixture), "@rows[i][537]", "@rows[(i + 1) mod Width][2]")
    cross = replace(cross, "if observed^ <> 'A' then Halt(21);", """if observed^ <> 'B' then Halt(45);
  observed^ := '!';
  if KeepAll then
  begin
    if retained[1][2] <> '!' then Halt(46);
  end
  else if retained[1][2] <> 'D' then Halt(47);""")
    # A whole array saved after the first drain must keep all its strings.
    group = replace(fixture, "function Run", """type TGroup = array[0..Width-1] of string;
var snapshot: record group: TGroup; end;

function Run""")
    group = replace(group, "rows: array[0..Width-1] of string;", "rows: TGroup;")
    group = replace(group, "  end;\n  for i := 0 to Width * Batches",
                    "    if batch = 0 then snapshot.group := rows;\n  end;\n  for i := 0 to Width * Batches")
    group = replace(group, "  Result := sum;", """  GcCollect;
  for i := 0 to Width-1 do
    if snapshot.group[i][1] <> Chr(65 + i mod 26) then Halt(48);
  snapshot.group[0][1] := '?';
  if KeepAll then
  begin
    if retained[0][1] <> 'A' then Halt(49);
  end
  else if retained[0][1] <> 'C' then Halt(50);
  Result := sum;""")
    for name, source in (("cross-row", cross), ("aggregate", group)):
        exe = program(name, source)
        for hold, checksum in (("ring", "4096 1389511872"), ("all", "4096 2069217152")):
            if execute(exe, hold) != [checksum]:
                raise ValueError(f"{target} {name}/{hold}: published storage")
    print(f"ok exclusivecopy {target}")


check_target("amd64", build, [])
check_target("arm64", arm_units, [qemu.resolve(), "-cpu", "cortex-a53"])
