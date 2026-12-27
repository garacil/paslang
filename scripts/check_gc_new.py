#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check both sides of each small allocation boundary and reuse after a dirty refill."""
from pathlib import Path
import os
import re
import subprocess
import sys


def fixture():
    # Exercise exact and rounded requests. GetMem uses the runtime lookup.
    classes = [16, 24, 32, 48, 64, 80, 96, 112, 128, 144, 160, 176, 192, 208, 224,
               240, 256, 288, 320, 352, 384, 416, 448, 480, 512, 576, 640, 704, 768,
               896, 1024, 1152, 1280, 1408, 1536, 1792, 2048, 2304, 2688, 3072,
               3200, 3456, 4096, 4864, 5376, 6144, 6528, 6784, 6912, 8192, 9472,
               9728, 10240, 10880, 12288, 13568, 14336, 16384, 18432, 19072,
               20480, 21760, 24576, 27264, 28672, 32768]
    sizes = [15, 16] + [n for lo, hi in zip(classes, classes[1:]) for n in (lo + 1, hi)] + [32769]
    types = [f"T{n} = array[1..{n}] of Byte;" for n in sizes]
    names = [f"P{n}: ^T{n};" for n in sizes]
    checks = [f"New(P{n}); Check(P{n}, {n});" for n in sizes]
    lines = '\n  '.join
    return f"""program gcnew;
uses pasheap;
type
  {lines(types)}
  TLink = record Child: ^T32; Tag: Integer; end;
var
  {lines(names)}
  Link: ^TLink;
  Keep: array[0..1023] of ^T32;
  Slots: array[0..1023] of ^T24;
  I, J: Integer;
  Text, Part: string;

procedure Check(P: Pointer; N: Integer);
var Q: Pointer; K: Integer;
begin
  Q := GetMem(N, 0);
  if (MemSize(P) <> MemSize(Q)) or (MemSize(P) < N) then Halt(1);
  for K := 0 to N - 1 do
    if (PByte(P) + K)^ <> 0 then Halt(2);
  (PByte(P) + N - 1)^ := 42;
end;

begin
  New(Link);
  New(Link^.Child);
  Link^.Child^[1] := 93;
  {lines(checks)}
  Text := StringOfChar('X', 60);
  for I := 0 to High(Keep) do
  begin
    New(Keep[I]);
    for J := 1 to 32 do Keep[I]^[J] := 99;
  end;
  for I := 0 to High(Keep) do
    if I mod 64 <> 0 then Keep[I] := nil;
  GcCollect;
  {{ Copy can take a dirty run of 32-byte slots. New must clear its
    own slot even if the previous allocation overwrote its payload. }}
  for I := 0 to High(Keep) do
    if I mod 64 <> 0 then
    begin
      Part := Copy(Text, 2, 31);
      New(Keep[I]);
      for J := 1 to 32 do
        if Keep[I]^[J] <> 0 then Halt(3);
      Keep[I]^[32] := 77;
      if Part[31] <> 'X' then Halt(4);
    end;
  GcCollect;
  if (Link^.Child^[1] <> 93) or (HeapCheck <> 0) then Halt(5);
  for I := 0 to High(Keep) do
    if I mod 64 = 0 then
    begin
      if Keep[I]^[32] <> 99 then Halt(6);
    end
    else if Keep[I]^[32] <> 77 then Halt(7);
  {{ Leave gaps of 10, 11 and 21 slots between live guards. The
    free ranges straddle 256 bytes with different base alignments. }}
  for I := 0 to High(Slots) do
  begin
    New(Slots[I]);
    for J := 1 to 24 do Slots[I]^[J] := 93;
  end;
  for I := 0 to High(Slots) do
    if (I mod 45 <> 0) and (I mod 45 <> 11) and (I mod 45 <> 23) then
      Slots[I] := nil;
  GcCollect;
  for I := 0 to High(Slots) do
    if Slots[I] = nil then
    begin
      New(Slots[I]);
      for J := 1 to 24 do
      begin
        if Slots[I]^[J] <> 0 then Halt(8);
        Slots[I]^[J] := 47;
      end;
    end;
  for I := 0 to High(Slots) do
    for J := 1 to 24 do
      if (I mod 45 = 0) or (I mod 45 = 11) or (I mod 45 = 23) then
      begin
        if Slots[I]^[J] <> 93 then Halt(9);
      end
      else if Slots[I]^[J] <> 47 then Halt(10);
  if HeapCheck <> 0 then Halt(11);
  WriteLn('ok');
end.
"""


def check_loop(compiler, units, root, target, cpu, runner, env):
    # A folded limit and an independent allocation leave the induction
    # fact intact. A register may hold the result until the next safepoint.
    binary = root / f'newloop-{target}-{cpu}'
    source = Path(__file__).resolve().parents[1] / 'testdata' / 'newloop.paslang'
    subprocess.run([compiler, '-target', target, '-cpu', cpu, '-Fu', units,
                    '-o', binary, source], check=True)
    for count in ('1', '4'):
        settings = dict(env, PASLANG_MAXPROCS=count, PASLANG_GCSTRESS='3',
                        PASLANG_GCVERIFY='1', PASLANG_GCPOISON='1')
        out = subprocess.check_output([*runner, binary], env=settings, timeout=120)
        if out != b'ok\n':
            raise SystemExit(f'{binary} unexpected loop result {out!r}')
    asm = binary.with_suffix('.s').read_text()
    body = asm.split('\np_f.0_4_fill:\n', 1)[1].split('.cfi_endproc', 1)[0]
    after = body.split(' pas_new.4\n', 1)[1]
    first = next(line.strip() for line in after.splitlines() if line.startswith('  ') and
                 not line.strip().startswith('.'))
    direct = r'mov x\d+, x0' if target == 'arm64' else r'movq %rax, %r\w+'
    if 'rt_boundsfail' in body or not re.fullmatch(direct, first):
        raise SystemExit(f'{binary} bounds call={"rt_boundsfail" in body}, after New: {first}')
    packed = 'addp d' if target == 'arm64' else 'paddq '
    if packed not in body:
        raise SystemExit(f'{binary} missing packed record sum')
    print(binary.name, 'ok bounded store, allocation result, packed sum and range faults')


def main(compiler, directory, *qemu):
    root = Path(directory)
    source = root / 'gcnew.paslang'
    source.write_text(fixture())
    clean = {k: v for k, v in os.environ.items() if not k.startswith('PASLANG_')}
    for target, cpu in [('amd64', 'base'), ('amd64', 'native'), ('arm64', 'base'), ('arm64', 'max')]:
        arm = target == 'arm64'
        runner = [*qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if arm else []
        binary = root / f'gcnew-{target}-{cpu}'
        units = root / 'a64' if arm else root
        check_loop(compiler, units, root, target, cpu, runner, clean)
        subprocess.run([compiler, '-target', target, '-cpu', cpu, '-Fu', units,
                        '-o', binary, source], check=True)
        for settings in (dict(PASLANG_MAXPROCS='1'),
                         dict(PASLANG_MAXPROCS='8', PASLANG_GCSTRESS='7',
                              PASLANG_GCVERIFY='1', PASLANG_GCPOISON='1')):
            out = subprocess.check_output([*runner, binary], env=dict(clean, **settings), timeout=180)
            if out != b'ok\n':
                raise SystemExit(f'{binary} unexpected output {out!r}')
        asm = binary.with_suffix('.s').read_text()
        if not arm:
            refill = asm.split('\n.al_rfzero:\n', 1)[1].split('\n.al_large:', 1)[0]
            wide = 'jmp .al_wide' in asm
            if wide != ('vpxor %xmm0' in refill) or (cpu == 'base' and wide):
                raise SystemExit(f'{binary} inconsistent refill paths')
            if wide and ('cmpq $256, %rcx' not in refill or
                         refill.count('vmovdqa %ymm0,') != 4 or
                         refill.count('vmovdqu %ymm0,') != 5 or
                         'leaq -128(%rdi,%rcx), %rcx' not in refill or
                         'vzeroupper' not in refill):
                raise SystemExit(f'{binary} wrong free run clear')
        # In order, the scanned link, its child, the tiny request, the
        # exact/rounded pairs and a large request. Later New calls use
        # the same local leaf, even when storing into a global array.
        main_body = asm.split('pas_main:', 1)[1]
        calls = re.findall(r'^  (?:call|bl) (rt_alloc|pas_new\.\d+)$', main_body, re.M)
        wanted = ['rt_alloc', 'pas_new.4', 'rt_alloc', 'pas_new.2']
        wanted += [f'pas_new.{k}' for k in range(3, 68) for _ in range(2)]
        wanted += ['rt_alloc', 'pas_new.4', 'pas_new.4']
        if calls[:len(wanted)] != wanted or asm.count('\npas_new.4:\n') != 1:
            raise SystemExit(f'{binary} wrong fixed-size allocation classes {calls[:len(wanted)]}')
        print(binary.name, 'ok fixed-size New and dirty slot reuse')


if __name__ == '__main__':
    main(*sys.argv[1:])
