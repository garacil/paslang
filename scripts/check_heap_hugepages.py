#!/usr/bin/env python3
# This file is part of paslang's tests.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later. See COPYING.

"""Check the Linux VM policy for heap chunks and sparse runtime storage."""

from pathlib import Path
import os
import re
import select
import subprocess
import sys
from tempfile import TemporaryDirectory

PROGRAM = """program heapusage;
var b, stop: string; bytes, i: Integer; userpages: array[0..131071] of Byte;
begin
  bytes := 16384;
  if ParamCount > 0 then
    bytes := PMD_BYTES * 3 + 16384;
  SetLength(b, bytes);
  i := 1;
  while i <= bytes do
  begin
    b[i] := 'x';
    i := i + 4096;
  end;
  if ParamCount = 0 then GcCollect;
  WriteLn(Integer(@b[1]), ' ', Integer(@b[bytes]), ' ', Integer(@userpages[65536]), ' ',
          MemBase(@userpages[65536]), ' ', MemEnd(@userpages[65536]), ' ', HeapStat(68));
  ReadLn(stop);
  if b[1] <> 'x' then
    Halt(1);
end.
"""

TIMER_PROGRAM = """program timerusage;
var reply: string; p: Integer;
function TimerMapping: Integer;
begin
  asm amd64 (Result: out rax)
    movq rt_allp(%rip), %rax
    movq 2144(%rax), %rax
  end;
  asm arm64 (Result: out x0)
    adrp x0, rt_allp
    ldr x0, [x0, :lo12:rt_allp]
    ldr x0, [x0, #2144]
  end;
end;
begin
  Sleep(5);
  p := TimerMapping;
  if p = 0 then Halt(1);
  WriteLn(p, ' ', p);
  ReadLn(reply);
end.
"""


MAPPING = re.compile(r'^([0-9a-f]+)-([0-9a-f]+) ([r-])', re.MULTILINE)


def sparse_addresses(image):
    # Sample inside the collector's root log and stack-page index, and the
    # scheduler's per-thread records. nm reports addresses in the linked ELF.
    names = ('v_pasheap.gcrootnoted', 'v_pasheap.stackpageindex', 'rt_allg0')
    symbols = {}
    for line in subprocess.check_output(['nm', '-P', image], text=True).splitlines():
        fields = line.split()
        if fields[0] in names:
            symbols[fields[0]] = int(fields[2], 16)
    return {name: symbols[name] for name in names}


def vm_pages(pid, addresses):
    smaps = Path(f'/proc/{pid}/smaps').read_text()
    mappings = list(MAPPING.finditer(smaps))
    result = []
    for address in addresses:
        for i, m in enumerate(mappings):
            if int(m[1], 16) <= address < int(m[2], 16):
                end = mappings[i + 1].start() if i + 1 < len(mappings) else len(smaps)
                record = smaps[m.end():end]
                flags = re.search(r'^VmFlags: (.*)$', record, re.MULTILINE)
                huge = re.search(r'^AnonHugePages:\s+(\d+) kB$', record, re.MULTILINE)
                if flags is None or huge is None:
                    raise RuntimeError(f'incomplete smaps record for {address:#x}')
                result.append((set(flags[1].split()), int(huge[1])))
                break
        else:
            raise RuntimeError(f'no mapping for {address:#x}')
    return result


def present_pages(pid, address, count):
    page = os.sysconf('SC_PAGE_SIZE')
    with open(f'/proc/{pid}/pagemap', 'rb') as pagemap:
        pagemap.seek((address // page) * 8)
        words = pagemap.read(count * 8)
    if len(words) != count * 8:
        raise RuntimeError(f'incomplete page map for {address:#x}')
    return sum(int.from_bytes(words[i:i + 8], sys.byteorder) >> 63
               for i in range(0, len(words), 8))


def check_startup(image):
    # The kernel can decline a huge-page fault even with THP always on.
    # Check that both madvise calls precede the first store of a global.
    assembly = image.with_suffix('.s').read_text()
    entry = assembly.split('\n_start:\n', 1)[1].split('rt_argc', 1)[0]
    calls = re.split(r'^  (?:syscall|svc #0)$', entry, flags=re.MULTILINE)[:-1]
    for section in ('pasgcwork', 'pasrtwork'):
        if not any('__start_' + section in call and '__stop_' + section in call for call in calls):
            raise RuntimeError(f'{image}: {section} advice missing before rt_argc')


def check_global_range(pid, base, user, limit):
    # MemBase..MemEnd is a single object for checked pointer arithmetic.
    # Inspect the mappings without faulting in the sparse collector tables.
    if not 0 < base <= user < limit:
        raise RuntimeError(f'global {user:#x} outside reported range {base:#x}..{limit:#x}')
    cursor = base
    for m in MAPPING.finditer(Path(f'/proc/{pid}/maps').read_text()):
        low, high = int(m[1], 16), int(m[2], 16)
        if low <= cursor < high and m[3] == 'r':
            cursor = high
            if cursor >= limit:
                return
    raise RuntimeError(f'unreadable global address {cursor:#x} in {base:#x}..{limit:#x}')


def check_image(argv, large, sparse=None):
    args = ['large'] if large else []
    env = dict(os.environ, PASLANG_MAXPROCS='1')
    with subprocess.Popen(argv + args, env=env, stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE) as p:
        try:
            ready, _, _ = select.select([p.stdout], [], [], 30)
            if not ready:
                raise RuntimeError(f'no heap address from {argv!r}')
            addresses = list(map(int, p.stdout.readline().split()))
            if sparse:
                first, last, user, base, limit, stack_entries = addresses
                check_global_range(p.pid, base, user, limit)
                addresses = [first, last, user, *(base + 65536 for base in sparse.values())]
            (head, _), (tail, _), *static = vm_pages(p.pid, addresses)
            if ('hg' if large else 'nh') not in head or 'nh' not in tail:
                raise RuntimeError(f'{argv!r} large={large}: heap VM flags {head}, {tail}')
            if sparse:
                if not large:
                    # Each occupied slot can touch at most one page. Exclude
                    # partial boundary pages shared with neighboring globals.
                    page = os.sysconf('SC_PAGE_SIZE')
                    index = sparse['v_pasheap.stackpageindex']
                    first_page = (index + page - 1) // page
                    limit_page = (index + 4 * 1024 * 1024) // page
                    resident = present_pages(p.pid, first_page * page, limit_page - first_page)
                    if resident > stack_entries:
                        raise RuntimeError(f'{argv!r}: sparse stack index populated unused pages')
                user, *work = static
                if 'nh' in user[0]:
                    raise RuntimeError(f'{argv!r}: ordinary global has no-huge-page advice')
                for name, (flags, huge_kib) in zip(sparse, work, strict=True):
                    # Late advice can leave a huge page faulted during startup.
                    if 'nh' not in flags or huge_kib:
                        raise RuntimeError(f'{argv!r}: {name} has flags {sorted(flags)}, '
                                           f'AnonHugePages {huge_kib} KiB')
            out, err = p.communicate(b'\n', timeout=30)
            if p.returncode or out or err:
                raise RuntimeError(f'{argv!r}: exit={p.returncode}, output={out!r}, error={err!r}')
        finally:
            if p.poll() is None:
                p.kill()
                p.communicate(timeout=5)


def check(compiler, sdk, work, qemu, pmd):
    source = work / 'heapusage.paslang'
    source.write_text(PROGRAM.replace('PMD_BYTES', str(pmd)))
    timer_source = work / 'timerusage.paslang'
    timer_source.write_text(TIMER_PROGRAM)
    for target, units, launch in (('amd64', sdk, []), ('arm64', sdk / 'a64', [str(qemu)])):
        image = work / target
        subprocess.run([compiler, '-target', target, '-cpu', 'base', '-Fu', units,
                        '-o', image, source], check=True, timeout=90)
        check_startup(image)
        sparse = sparse_addresses(image)
        for large in (False, True):
            check_image(launch + [str(image)], large, sparse)
        timer = work / f'{target}-timer'
        subprocess.run([compiler, '-target', target, '-cpu', 'base', '-Fu', units,
                        '-o', timer, timer_source], check=True, timeout=90)
        check_image(launch + [str(timer)], False)


def main():
    if len(sys.argv) != 4:
        raise SystemExit('usage: check_heap_hugepages.py compiler builddir qemu')
    compiler, sdk, qemu = (Path(arg).resolve() for arg in sys.argv[1:])
    pmd_file = Path('/sys/kernel/mm/transparent_hugepage/hpage_pmd_size')
    if not pmd_file.exists():
        print('heap huge-page policy: skipped, Linux THP unavailable')
        return
    pmd = int(pmd_file.read_text())
    with TemporaryDirectory(prefix='heap-hugepages-', dir=sdk) as folder:
        check(compiler, sdk, Path(folder), qemu, pmd)
    print('THP policy of heap chunks, timer and static runtime storage checked on amd64 and arm64')


if __name__ == '__main__':
    main()
