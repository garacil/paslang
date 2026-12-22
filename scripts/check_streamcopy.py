#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check the streaming words, their CPU selection and the managed fallback."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def check_base_unit(cc, units, folder):
    # A base unit may be linked with a wider native program. Exercise
    # both overlap directions as well as equality and adjacent ranges.
    source = folder / 'basecopy.paslang'
    source.write_text('''unit basecopy;
interface
procedure Transfer(Src, Dst: PByte; N: Integer);
implementation
procedure Transfer(Src, Dst: PByte; N: Integer);
begin
  Move(Src^, Dst^, N);
end;
end.
''')
    unit = source.with_suffix('')
    subprocess.run([cc, '-cpu', 'base', '-target', 'amd64', '-Fu', units,
                    '-c', '-o', unit, source], check=True, timeout=30)
    if 'call rt_memcpy_base\n' not in unit.with_suffix('.s').read_text():
        raise SystemExit('base unit does not request the SSE2 copy entry')
    program = folder / 'mixed.paslang'
    program.write_text('''program mixed;
uses basecopy;
var a: array[0..1023] of Byte;
    n, d, i, start, expected: Integer;
begin
  for n := 0 to 258 do
    for d := -n - 1 to n + 1 do
    begin
      start := 320 + d;
      for i := 0 to High(a) do a[i] := Byte(i);
      Transfer(@a[320], @a[start], n);
      for i := 0 to High(a) do
      begin
        expected := i;
        if (i >= start) and (i < start + n) then expected := i - d;
        if a[i] <> Byte(expected) then Halt(1);
      end;
    end;
end.
''')
    exe = program.with_suffix('')
    for cpu in ('base', 'native'):
        subprocess.run([cc, '-cpu', cpu, '-Fu', folder, '-Fu', units,
                        '-o', exe, program], check=True, timeout=30)
        subprocess.run([exe], check=True, timeout=30)
    subprocess.run([cc, '-cpu', 'v3', '-target', 'amd64', '-Fu', units,
                    '-c', '-o', unit, source], check=True, timeout=30)
    # Skip the GC map label at the return PC.
    instructions = [line.strip() for line in unit.with_suffix('.s').read_text().splitlines()
                    if line.startswith('  ') and not line.startswith('  .')]
    if 'call rt_memcpy\nvzeroupper' not in '\n'.join(instructions):
        raise SystemExit('AVX unit returns to SSE with dirty upper lanes')


def main():
    cc, units, target = sys.argv[1:]
    arm = target == 'arm64'
    with tempfile.TemporaryDirectory(dir=units) as tmp:
        source = Path(tmp) / 'probe.paslang'
        exe = Path(tmp) / 'probe'

        def compile_case(code, cpu='base', safe=False, error=None):
            prefix = 'safe ' if safe else ''
            source.write_text(f'{prefix}program probe; var p: Pointer; n: Integer; '
                              'a, b: V256; v: V128; s, t: string; '
                              'src, dst: PByte; i, j: Integer; '
                              f'begin {code}; end.\n')
            result = subprocess.run(
                [cc, '-target', target, '-cpu', cpu, '-Fu', units, '-o', exe, source],
                text=True, capture_output=True, timeout=30,
                env=dict(os.environ, LC_ALL='C', LANGUAGE='C'))
            if result.returncode != int(bool(error)) or (error and error not in result.stderr):
                raise SystemExit(f'{source.read_text()}{result}')

        def check_link(needed):
            symbols = subprocess.check_output(['nm', '--defined-only', exe], text=True)
            linked = any(line.endswith(' rt_movent') for line in symbols.splitlines())
            if needed != linked:
                raise SystemExit(f'{target} linked rt_movent={linked}, expected {needed}')

        compile_case('Move(a,b,n)')
        check_link(False)
        if not arm:
            if os.uname().machine == 'x86_64':
                check_base_unit(cc, units, Path(tmp))
            # With plain variables and the same byte index, materialize
            # the offset once. A different destination index must survive.
            for index in ('i', 'j'):
                compile_case(f'Move(src[i], dst[{index}], n)')
                user = exe.with_suffix('.s').read_text().split('pas_main:', 1)[1]
                before = user.split('call rt_memcpy', 1)[0]
                if index == 'i' and ('pushq %rax' in before or
                                     before.count('v_i(%rip)') != 1):
                    raise SystemExit('repeated or spilled shared Move index')
                if index == 'j' and 'v_j(%rip)' not in before:
                    raise SystemExit('lost independent Move index')
            # A call in a sibling arm keeps the index in memory. Only
            # identical byte indices can share the one-byte fast path.
            for index in ('i', 'j'):
                compile_case(f'case n of 1: Move(src[i], dst[{index}], n); 2: WriteLn(n); end')
                user = exe.with_suffix('.s').read_text().split('pas_main:', 1)[1]
                before = user.split('call rt_memcpy', 1)[0]
                byte = ('movzbl (%rsi,%rax), %ecx' in before and
                        'movb %cl, (%rdi,%rax)' in before)
                if byte != (index == 'i') or (byte and 'cmpq $1, %rcx' not in before):
                    raise SystemExit('unexpected indexed byte copy selection')
        for code, error in [
            ('MoveNT(a,b,0.5)', 'integer byte count'),
            ('MoveNT(a,b,33)', 'pointer outside its object'),
            ('MoveNT(a,v,17)', 'pointer outside its object'),
            ('VStoreNT(p)', 'takes 2 arguments'),
            ('VStoreNT(@n,a)', 'pointer outside its object'),
            ('VStoreNT(@v,a)', 'pointer outside its object'),
            ('VStoreNT(p,7)', 'takes a V128 or a V256'),
            ('VStoreNT(1,b)', 'takes a pointer'),
            ('PrefetchNTA(1)', 'takes a pointer'),
            ('PrefetchNTA(p,p)', 'takes 1 argument'),
        ]:
            compile_case(code, error=error)
        for code in ('PrefetchNTA(p)', 'VStoreNT(p,v)'):
            compile_case(code, safe=True, error='safe code does not see memory')

        for cpu in ('base', 'max' if arm else 'v3'):
            compile_case('PrefetchNTA(p); VStoreNT(p,v); VStoreNT(p,b); StoreFence; '
                         'MoveNT(a,b,n); MoveNT(s,t,SizeOf(s))', cpu)
            check_link(True)
            asm = exe.with_suffix('.s').read_text()
            user = asm.split('pas_main:', 1)[1].split('rt_morestack:', 1)[0]
            call = 'bl ' if arm else 'call '
            required = [call + 'rt_movent', call + 'p_f.7_pasheap11_gcprobemove']
            if arm:
                required += ['prfm pldl1strm', 'stnp d16, d17', 'stnp q16, q17']
                bulk, fence = 'stnp q30, q31', 'dmb ishst'
            else:
                required += ['prefetchnta', 'movntdq %xmm0']
                required += ['movntdq %xmm1' if cpu == 'base' else 'vmovntdq %ymm0']
                bulk = 'movntdq %xmm14' if cpu == 'base' else 'vmovntdq %ymm14'
                fence = 'sfence'
                if cpu == 'base' and 'vmovntdq' in asm:
                    raise SystemExit('AVX in the base program')
            for instruction in required:
                if instruction not in user:
                    raise SystemExit(f'{target} {cpu} lacks {instruction}')
            kernel = asm.split('\nrt_movent:\n', 1)[1].split('\n.globl rt_', 1)[0]
            if not (0 <= kernel.find(bulk) < kernel.find(fence) < kernel.find(call + 'rt_yieldpoint')):
                raise SystemExit(f'{target} {cpu} needs a fenced, preemptible copy')
            if not arm:
                nt = kernel.split('.popsection', 1)[0]
                # Keep every scheduler poll. Only a taken poll and the
                # exit need to publish the preceding streaming stores.
                if ('jne .mnt_ny\n  sfence\n  call rt_yieldpoint' not in nt or
                        '.mnt_tail:\n  sfence' not in nt or nt.count('sfence') != 2):
                    raise SystemExit(f'{cpu}: missing migration or exit fence')
                if 'jbe .mnt_step\n  prefetchnta 448(%rsi)\n  prefetchnta 640(%rsi)' not in nt:
                    raise SystemExit(f'{cpu}: prefetch must stay inside the piece')
                # An ordinary copy may use either direction only after
                # ruling out overlap. Check both prefetch bounds as well.
                copy = asm.split('\nrt_memcpy:\n', 1)[1].split('\n.mcp_words:', 1)[0]
                reverse = '.mcp_rev:' in copy
                if reverse != (cpu == 'v3'):
                    raise SystemExit(f'{cpu}: unexpected reverse AVX copy selection')
                medium = '.mcp_medium:' in copy
                if medium != reverse:
                    raise SystemExit(f'{cpu}: expected medium AVX moves only with AVX')
                entry = asm.split('\nrt_memcpy_base:\n', 1)[1].split('\nrt_memcpy:\n', 1)[0]
                if medium:
                    if (entry.count('jb .mcp_words') != 2 or 'ja rt_memcpy' not in entry or
                            'jmp .mcp_sse' not in entry):
                        raise SystemExit('missing size or overlap guard for the SSE2 entry')
                    guards, middle = copy.split('.mcp_medium:', 1)
                    middle = middle.split('.mcp_sse:', 1)[0]
                    if (guards.count('jb .mcp_words') != 2 or 'call ' in middle or
                            'vmovdqu %ymm15, (%rsp)' not in middle or
                            'vmovdqu (%rsp), %ymm15' not in middle or
                            'vmovdqu 1(%rsi), %ymm15' not in middle or
                            'vmovdqu -32(%rsi,%rcx), %ymm15' not in middle or
                            middle.count('vmovdqa %ymm15,') != 7):
                        raise SystemExit('expected a disjoint copy with one saved vector and bounded ends')
                if reverse:
                    bulk = copy.split('.mcp_long:', 1)[1]
                    if copy.split('.mcp_long:', 1)[0].count('jb .mcp_words') != 2:
                        raise SystemExit('missing disjointness checks')
                    for block, distance, label, base, sign in (
                            ('rev', 1280, 'body', '%rdi,%rcx', '-'),
                            ('bulk', 1024, 'step', '%rdi', '')):
                        expected = (f'.mcp_{block}:\n  cmpl ${distance + 64}, %ecx\n'
                                    f'  jbe .mcp_{label}\n'
                                    f'  prefetcht0 {sign}{distance}({base})\n'
                                    f'  prefetcht0 {sign}{distance + 64}({base})\n'
                                    f'.mcp_{label}:')
                        if expected not in bulk:
                            raise SystemExit(f'unbounded ordinary copy hints in {block}')
    print('ok streaming words', target)


if __name__ == '__main__':
    main()
