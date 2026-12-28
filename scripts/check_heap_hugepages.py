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
  if ParamCount > 1 then
    bytes := PMD_BYTES * 10 + 16384;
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
  if ParamCount > 1 then
  begin
    { Check the first-touch path with and without large pages.
      Older kernels can reject the process-local request. }
    if RotateRight(RotateLeft(b, 3), 3) <> b then Halt(2);
    if Amd64 = 1 then
    begin
      if Syscall(157, 41, 1, 0, 0, 0) = 0 then
        if RotateRight(RotateLeft(b, 11), 11) <> b then Halt(3);
    end;
  end;
  if b[1] <> 'x' then
    Halt(1);
end.
"""

# Hold the heap just inside the next PMD. The policy concerns the
# mapping flags, even if Linux cannot supply the physical huge page.
BURST_PROGRAM = """program burstpages;
uses pasheap;
var
  blocks: array[0..17407] of array of Byte;
  pad: array of Byte;
  i, first, addr, boundary: Integer;
  reply: string;
begin
  if not GcConfigure(-1, 0) then Halt(1);
  if ParamCount > 0 then SetLength(pad, 1048576);
  for i := 0 to High(blocks) do
  begin
    SetLength(blocks[i], 256);
    addr := Integer(@blocks[i][0]);
    if i = 0 then
    begin
      first := addr;
      boundary := (first and (-2097152)) + 2097152;
    end;
    if addr >= boundary then
    begin
      WriteLn(addr);
      ReadLn(reply);
      Inc(boundary, 2097152);
      if boundary > first + 4194304 then Exit;
    end;
  end;
  Halt(2);
end.
"""

# Packed copy spans are handed out a few slots at a time. Stop inside a
# newly entered chunk, before the next span could finish it. No test
# assumes that the kernel can actually supply a huge page.
GROWTH_PROGRAM = """program growth;
uses pasheap;
const
  Chunk = PMD_BYTES;
  N = 65539;
var
  rows: array of string;
  sparse, growth: array of Byte;
  reply: string;

procedure Fill;
var
  src: string;
  i, last: Integer;
begin
  src := StringOfChar('a', N);
  SetLength(rows, 10 * Chunk div N);
  for i := 0 to High(rows) do
  begin
    rows[i] := Copy(src, 1, N);
    last := Integer(@rows[i][N]);
    if (i * N >= 6 * Chunk) and (last mod Chunk < Chunk div 8) then
    begin
      WriteLn(Integer(@rows[0][1]), ' ', last);
      ReadLn(reply);
      SetLength(sparse, 3 * Chunk + 16384);
      sparse[High(sparse)] := 11;
      WriteLn(Integer(@sparse[High(sparse)]));
      ReadLn(reply);
      if (sparse[0] <> 0) or (sparse[High(sparse)] <> 11) then Halt(2);
      if (GcCollect <> 1) or (HeapCheck <> 0) then Halt(3);
      if (rows[0][1] <> 'a') or (rows[i][N] <> 'a') then Halt(4);
      Exit;
    end;
  end;
  Halt(5);
end;

begin
  if not GcConfigure(-1, 1048576) then Halt(1);
  Fill;
  rows := nil;
  sparse := nil;
  if (GcCollect <> 1) or (GcCollect <> 1) or (HeapCheck <> 0) then Halt(6);
  WriteLn(HeapStat(4), ' ', HeapStat(6));
  ReadLn(reply);
  { Too large for the sparse tail alone. Reuse the dropped copies. }
  SetLength(sparse, 4 * Chunk);
  if (sparse[0] <> 0) or (sparse[High(sparse)] <> 0) then Halt(7);
  sparse[High(sparse)] := 17;
  WriteLn(Integer(@sparse[0]), ' ', HeapStat(4), ' ', HeapStat(6));
  ReadLn(reply);
  { Extend the cursor past the partially released chunk. }
  SetLength(growth, 8 * Chunk);
  growth[High(growth)] := 29;
  WriteLn(Integer(@growth[0]));
  ReadLn(reply);
  if growth[High(growth)] <> 29 then Halt(9);
  if (sparse[High(sparse)] <> 17) or (HeapCheck <> 0) then Halt(8);
end.
"""

ALIGN_PROGRAM = """program alignspan;
uses pasheap;
const Chunk = 2097152;
var prefix, whole, next: array of Byte;
    first, base, tail, available: Integer;
begin
  if not GcConfigure(-1, 1048576) then Halt(1);
  SetLength(prefix, 131072);
  first := Integer(@prefix[0]);
  prefix[0] := 72;
  if ParamCount = 0 then SetLength(whole, Chunk * 2)
  else if ParamStr(1) = 'tail' then SetLength(whole, Chunk * 2 + Chunk div 2)
  else SetLength(whole, Chunk * 5 + 8192);
  base := Integer(@whole[0]);
  if base mod Chunk <> 0 then Halt(2);
  whole[0] := 56;
  whole[High(whole)] := 23;
  available := HeapStat(6);
  SetLength(next, 262144);
  tail := Integer(@next[0]);
  if (tail < first + Length(prefix)) or (tail + Length(next) > base) then Halt(3);
  if HeapStat(6) + Length(next) <> available then Halt(4);
  if (next[0] <> 0) or (next[High(next)] <> 0) then Halt(5);
  next[0] := 19;
  if (GcCollect <> 1) or (HeapCheck <> 0) then Halt(6);
  if (prefix[0] <> 72) or (whole[0] <> 56) or (whole[High(whole)] <> 23)
      or (next[0] <> 19) then Halt(7);
  WriteLn('ok');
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


def linked_addresses(image, names):
    symbols = {}
    for line in subprocess.check_output(['nm', '-P', image], text=True).splitlines():
        fields = line.split()
        if fields[0] in names:
            symbols[fields[0]] = int(fields[2], 16)
    return {name: symbols[name] for name in names}


def sparse_addresses(image):
    # Sample inside the collector's root log and stack-page index, and the
    # scheduler's per-thread records. nm reports addresses in the linked ELF.
    names = ('v_pasheap.gcrootnoted', 'v_pasheap.stackpageindex', 'rt_allg0')
    return linked_addresses(image, names)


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


def check_image(argv, large, sparse=None, bulk=False):
    args = ['large'] if large else []
    if bulk:
        args.append('bulk')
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
                if bulk:
                    policy = Path('/sys/kernel/mm/transparent_hugepage/enabled')
                    try:
                        default = policy.read_text().startswith('[always] ')
                    except OSError:
                        default = False
                    flags, _ = vm_pages(p.pid, [first + (12 << 20)])[0]
                    if 'nh' in flags or ('hg' in flags) == default:
                        raise RuntimeError(f'{argv!r}: default={default}, bulk advice {flags}')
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


def check_burst(argv):
    policy = Path('/sys/kernel/mm/transparent_hugepage/enabled')
    try:
        default = policy.read_text().startswith('[always] ')
    except OSError:
        default = False
    for workers, args in ((1, []), (8, ['sparse']), (8, [])):
        env = dict(os.environ, PASLANG_MAXPROCS=str(workers))
        with subprocess.Popen(argv + args, env=env, stdin=subprocess.PIPE,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE) as p:
            try:
                for chunk in (2, 3):
                    ready, _, _ = select.select([p.stdout], [], [], 30)
                    if not ready:
                        raise RuntimeError(f'{argv}: missing heap chunk {chunk}')
                    addr = int(p.stdout.readline())
                    flags, _ = vm_pages(p.pid, [addr])[0]
                    early = default and workers >= 8 and not args and chunk == 2
                    if ('hg' if early else 'nh') not in flags:
                        raise RuntimeError(f'{argv} {workers=} {args=} {chunk=} {flags=}')
                    p.stdin.write(b'\n')
                    p.stdin.flush()
                out, err = p.communicate(timeout=30)
                if p.returncode or out or err:
                    raise RuntimeError(f'{argv}: burst heap failed {out!r} {err!r}')
            finally:
                if p.poll() is None:
                    p.kill()
                    p.communicate(timeout=5)


def check_growth(argv, pmd, workers):
    env = dict(os.environ, PASLANG_MAXPROCS=str(workers))
    page = os.sysconf('SC_PAGE_SIZE')
    with subprocess.Popen(argv, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE) as p:
        def snapshot():
            if not select.select([p.stdout], [], [], 30)[0]:
                raise RuntimeError(f'{argv}: heap growth timed out')
            line = p.stdout.readline()
            if not line:
                raise RuntimeError(f'{argv}: exit {p.wait(timeout=5)}: {p.stderr.read()!r}')
            return list(map(int, line.split()))

        def advance():
            p.stdin.write(b'\n')
            p.stdin.flush()

        try:
            first, last = snapshot()
            if last - first < 5 * pmd or last % pmd >= pmd // 8:
                raise RuntimeError(f'{argv}: unexpected packed span addresses {first}, {last}')
            if 'hg' not in vm_pages(p.pid, [last])[0][0]:
                raise RuntimeError(f'{argv}: dense growth reached {last:#x} before huge-page advice')
            advance()
            tail, = snapshot()
            if 'nh' not in vm_pages(p.pid, [tail])[0][0]:
                raise RuntimeError(f'{argv}: speculative advice reached the sparse tail')
            advance()
            released, free = snapshot()
            if not 6 * pmd <= released <= free:
                raise RuntimeError(f'{argv}: dropped {released} of {free} free bytes')
            # Full chunks in the middle held only the dropped strings.
            start = (first // pmd + 1) * pmd
            count = (last // pmd * pmd - start) // page
            if present_pages(p.pid, start, count):
                raise RuntimeError(f'{argv}: dropped strings still resident')
            advance()
            base, remaining, unused = snapshot()
            if not (first - pmd <= base < last and
                    4 * pmd <= released - remaining < 5 * pmd and
                    free - unused == released - remaining):
                raise RuntimeError(f'{argv}: reuse at {base:#x}, {released, free, remaining, unused}')
            if 'nh' not in vm_pages(p.pid, [base + pmd])[0][0]:
                raise RuntimeError(f'{argv}: sparse reuse retained huge-page advice')
            if present_pages(p.pid, base, 4 * pmd // page) > 4:
                raise RuntimeError(f'{argv}: sparse reuse populated untouched pages')
            advance()
            fresh, = snapshot()
            if fresh <= tail or fresh // pmd != tail // pmd:
                raise RuntimeError(f'{argv}: missed the released tail {tail:#x} at {fresh:#x}')
            if 'nh' not in vm_pages(p.pid, [tail])[0][0]:
                raise RuntimeError(f'{argv}: cursor growth promoted a released hole')
            out, err = p.communicate(b'\n', timeout=30)
            if p.returncode or out or err:
                raise RuntimeError(f'{argv}: exit={p.returncode}, output={out!r}, error={err!r}')
        finally:
            if p.poll() is None:
                p.kill()
                p.communicate(timeout=5)


def check_parallel(argv, pmd):
    env = dict(os.environ, PASLANG_MAXPROCS='4')
    with subprocess.Popen(argv, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE) as p:
        try:
            if not select.select([p.stdout], [], [], 45)[0]:
                raise RuntimeError(f'{argv}: concurrent copies timed out')
            line = p.stdout.readline()
            if not line:
                raise RuntimeError(f'{argv}: exit {p.wait(timeout=5)}: {p.stderr.read()!r}')
            highest, used = map(int, line.split())
            if pmd == 2097152:
                # The heap starts on a PMD boundary. The last occupied
                # span can have unused slots after its last live copy.
                # With no free runs the cursor is exactly "used" bytes
                # from the base. Check the advice, not the kernel's
                # choice to back it with a huge page.
                base = (highest - used + pmd - 1) // pmd * pmd
                last = base + used - 1
                flags, _ = vm_pages(p.pid, [last])[0]
                if 'hg' not in flags:
                    raise RuntimeError(f'{argv}: packed workers reached {last:#x} with {flags}')
            out, err = p.communicate(b'\n', timeout=45)
            if p.returncode or out or err:
                raise RuntimeError(f'{argv}: exit={p.returncode}, output={out!r}, error={err!r}')
        finally:
            if p.poll() is None:
                p.kill()
                p.communicate(timeout=5)


def check_private(compiler, units, launch, work, target):
    for mode in ('ordinary', 'checkptr', 'debug'):
        image = work / f'{target}-private-{mode}'
        flags = [] if mode == 'ordinary' else ['-' + mode]
        subprocess.run([compiler, '-target', target, '-cpu', 'base', '-inline', '0',
                        *flags, '-Fu', units, '-o', image, 'testdata/privatepages.paslang'],
                       check=True, timeout=90)
        asm = image.with_suffix('.s').read_text()
        for name in ('batch', 'changing', 'publish'):
            code = re.search(rf'^p_f\.0_\d+_{name}:\n(.*?)^\s*\.cfi_endproc', asm, re.M | re.S)[1]
            eligible = mode == 'ordinary' and name == 'batch'
            if ('_scopedcopies' in code) != eligible or ('_releasecopies' in code) != eligible:
                raise RuntimeError(f'{image}: incorrect lifetime for {name}')
            if 'rt_strcopy' not in code:
                raise RuntimeError(f'{image}: lost the ordinary copy path in {name}')
        env = dict(os.environ, PASLANG_MAXPROCS='1', PASLANG_GCVERIFY='1', PASLANG_GCPOISON='1')
        args = ['scoped'] if mode == 'ordinary' else []
        run = subprocess.run([*launch, image, *args], env=env, capture_output=True, timeout=60)
        if (run.returncode, run.stdout, run.stderr) != (0, b'ok private copies\n', b''):
            raise RuntimeError(f'{image}: private copies failed, {run}')


def check_stack_layout(assembly, unit, arm):
    # A guard in a new mapping must follow its first store. This order
    # matters even on a host that cannot supply a huge page today.
    call = 'bl ' if arm else 'call '
    touch = 'str xzr, [x0, #4096]' if arm else 'movq $0, 4096(%rax)'
    span = assembly.split('\nrt_stackspan:\n')[1].split('\nrt_guard:\n')[0]
    # Small requests can exhaust several 16 KiB slabs before a shared
    # mapping pays off. A 128 KiB request should still share at once.
    # Keep the short allowance for more than eight per-P slabs.
    limits = (['cmp x9, #384, lsl #12', 'cmp x19, #32, lsl #12',
               'cmp x9, #32, lsl #12', 'b.lo .ss_private', 'cmp x10, #8', 'b.hi .ss_start']
              if arm else ['cmpq $1572864, 8(%rdi)', 'cmpq $131072, %rbx',
                           'cmpq $131072, 8(%rdi)', 'jb .ss_private',
                           'cmpq $8, rt_nproc(%rip)', 'ja .ss_start'])
    if not all(op in span.split('.ss_start:')[0] for op in limits):
        raise RuntimeError('wrong stack arena thresholds')
    for path in (span.split('.ss_take:')[0], span.split('.ss_large:')[1]):
        if path.count(call + 'rt_mmap\n  ' + touch) != 1:
            raise RuntimeError('missing first store in fresh stack mapping')
    fresh = assembly.split('\n.ns_fresh:\n')[1].split('\n.ns_have:\n')[0]
    if not 0 <= fresh.find(call + 'rt_stackspan') < fresh.find(call + 'rt_guard'):
        raise RuntimeError('stack guard must follow span acquisition')
    # Deep ranges are disjoint before the arena lock is released.
    # Their guards precede the optional prefault of the top 512 KiB.
    take = assembly.split('\n.ds_take:\n')[1].split('\n.ds_full:\n')[0]
    publish = 'str x9, [x0, #80]' if arm else 'movq %rax, 80(%rdi)'
    start = 'add x0, x19, #896, lsl #12' if arm else 'leaq 3670016(%rbx), %rdi'
    size = 'mov x1, #524288' if arm else 'movl $524288, %esi'
    advise = 'mov x2, #23' if arm else 'movl $23, %edx'
    if not (0 <= take.find(publish) < take.find(call + 'rt_unlock') <
            take.find(call + 'rt_guard') < take.find(start) < take.find(size) < take.find(advise)):
        raise RuntimeError('invalid reservation, guard or prefault of deep stack')
    # Keep a P's first slab demand paged. Advise only the new slab,
    # after saving the cursor and before handing out its first stack.
    refill = assembly.split('\n.ng_pmap:\n')[1].split('\n.ng_ptake:\n')[0]
    ops = (['str x0, [x19, #2104]', 'ldr x9, [x19, #2112]', 'str x1, [x19, #2112]',
            'cbz x9, .ng_ptake', 'mov x1, #16384', advise, 'mov x8, #233', 'svc #0']
           if arm else
           ['movq %rax, 2104(%rbx)', 'cmpq $0, 2112(%rbx)', 'movq %rcx, 2112(%rbx)',
            'je .ng_ptake', 'movq %rax, %rdi', 'movl $16384, %esi', advise,
            'movl $28, %eax', 'syscall'])
    for op in [call + 'rt_stackspan', *ops]:
        if op not in refill:
            raise RuntimeError(f'missing or misplaced stack refill operation: {op}')
        refill = refill.split(op, 1)[1]
    # M0 and replacement workers map separately. The initial workers
    # index backwards from the P array by their own immutable M id.
    worker = assembly.split('\nrt_workersig:\n')[1].split('\nrt_sigstack:\n')[0]
    code = (['ldr x10, [x21]', 'cmp x10, x9', 'b.hs rt_sigstack',
             'sub x0, x0, x10, lsl #14', 'b .sig_install'] if arm else
            ['movq (%r13), %rcx', 'cmpq rt_nproc(%rip), %rcx', 'jae rt_sigstack',
             'shlq $14, %rcx', 'subq %rcx, %rax', 'jmp .sig_install'])
    if call + 'rt_workersig' not in assembly or any(op not in worker for op in code):
        raise RuntimeError('incorrect worker signal stack')
    # The worker checks the scheduler side dynamically. The collector
    # must clear exactly that slot when it consumes a note.
    hint = unit.split('_roothintslot:\n')[1].split('.cfi_endproc')[0]
    shifts = re.findall(r'lsr .*?, #(\d+)' if arm else r'shrq \$(\d+),', hint)
    if shifts != ['10', '26']:
        raise RuntimeError(f'unexpected collector root hint shifts {shifts}')


def check_heap_start(image):
    # Inspect the linked storage, independently of THP availability,
    # demand paging under QEMU and noise in kernel accounting.
    names = ('gcheapstate', 'mworkers', 'maplo', 'genautointerval',
             'mhugepagemask', 'probevalueroots', 'probeknowstatic',
             'probestackindex', 'trackroots', 'adaptivemajors',
             'startedat', 'backgroundpolicy', 'activecaches', 'snapshotactive',
             'coordinatorenabled', 'gcprobereads', 'trackglobals',
             'probestaticwrites', 'spanindex')
    fields = linked_addresses(image, ['v_pasheap.' + n for n in names])
    pages = {a // 4096 for a in fields.values()}
    if len(pages) != 1:
        raise RuntimeError(f'{image}: collector startup fields occupy {len(pages)} pages')


def check_stack_spans(compiler, units, launch, work, target, cpu):
    image = work / f'{target}-stackspan-{cpu}'
    subprocess.run([compiler, '-target', target, '-cpu', cpu, '-Fu', units,
                    '-o', image, 'testdata/stackspan.paslang'], check=True, timeout=90)
    check_heap_start(image)
    check_stack_layout(image.with_suffix('.s').read_text(), (units / 'pasheap.s').read_text(),
                       target == 'arm64')
    # A larger stack arena must not put the generation read on syscall
    # return and the byte counter written by HandOut on the same line.
    entries = ('rt_lock', 'rt_runqput', 'rt_findrunnable', 'rt_execute',
               'rt_wakep', 'rt_syscall') if target == 'amd64' else ()
    names = ('rt_heapstate', 'rt_stdout', 'rt_sysmonnote', 'rt_npollwait')
    addresses = linked_addresses(image, (*names, *entries))
    stream = addresses['rt_stdout']
    if stream // 4096 != (stream + 127) // 4096:
        raise RuntimeError(f'{image}: stdout header and first 64 bytes on separate pages')
    if addresses['rt_sysmonnote'] // 128 == addresses['rt_npollwait'] // 128:
        raise RuntimeError(f'{image}: shared system monitor and poller counters')
    heap = addresses['rt_heapstate']
    if (heap + 216) // 128 == (heap + 240) // 128:
        raise RuntimeError(f'{image}: shared GC generation and allocation counter')
    if any(addresses[name] % 16 for name in entries):
        raise RuntimeError(f'{image}: unaligned scheduler entry')
    result = subprocess.run([*launch, image], env=dict(os.environ, PASLANG_MAXPROCS='1'),
                            capture_output=True, timeout=30)
    if (result.returncode, result.stdout, result.stderr) != (0, b'ok stack spans\n', b''):
        raise RuntimeError(f'{image}: stack growth or dispatch hint failed, {result}')
    print(f'ok stack spans {target} {cpu}')


def check(compiler, sdk, work, qemu, pmd):
    source = work / 'heapusage.paslang'
    source.write_text(PROGRAM.replace('PMD_BYTES', str(pmd)))
    growth = work / 'growth.paslang'
    growth.write_text(GROWTH_PROGRAM.replace('PMD_BYTES', str(pmd)))
    timer_source = work / 'timerusage.paslang'
    timer_source.write_text(TIMER_PROGRAM)
    for target, units, launch in (('amd64', sdk, []), ('arm64', sdk / 'a64', [str(qemu)])):
        check_private(compiler, units, launch, work, target)
        for cpu in ('base', 'native' if target == 'amd64' else 'max'):
            check_stack_spans(compiler, units, launch, work, target, cpu)
            if pmd == 2097152:
                burst = work / f'{target}-burst-{cpu}'
                probe = work / 'burstpages.paslang'
                probe.write_text(BURST_PROGRAM)
                subprocess.run([compiler, '-target', target, '-cpu', cpu, '-Fu', units,
                                '-o', burst, probe], check=True, timeout=90)
                check_burst(launch + [str(burst)])
                aligned = work / f'{target}-aligned-{cpu}'
                probe = work / 'alignspan.paslang'
                probe.write_text(ALIGN_PROGRAM)
                subprocess.run([compiler, '-target', target, '-cpu', cpu, '-Fu', units,
                                '-o', aligned, probe], check=True, timeout=90)
                for args in ([], ['partial'], ['tail']):
                    result = subprocess.run([*launch, aligned, *args], timeout=30, capture_output=True,
                                            env=dict(os.environ, PASLANG_MAXPROCS='1',
                                                     PASLANG_GCVERIFY='1'))
                    if (result.returncode, result.stdout, result.stderr) != (0, b'ok\n', b''):
                        raise RuntimeError(f'{aligned}: allocation or reuse failed, {result}')
            parallel = work / f'{target}-parallel-{cpu}'
            subprocess.run([compiler, '-target', target, '-cpu', cpu, '-Fu', units,
                            '-o', parallel, 'testdata/parallelpages.paslang'], check=True, timeout=90)
            check_parallel(launch + [str(parallel)], pmd)
            pages = work / f'{target}-copies-{cpu}'
            subprocess.run([compiler, '-target', target, '-cpu', cpu, '-Fu', units,
                            '-o', pages, 'scripts/bench/readplace/lifetime/pages/pages.paslang'],
                           check=True, timeout=90)
            asm = pages.with_suffix('.s').read_text()
            if '_scopedcopies' not in asm or '_releasecopies' not in asm:
                raise RuntimeError(f'{pages}: missing private storage or cleanup')
            for size, workers, score in ((65539, 4, 33658112), (65539, 1, 33655808),
                                         (65535, 4, 33656064), (65535, 1, 33653760),
                                         (0, 4, None), (65539, 3, None)):
                env = dict(os.environ, PASLANG_MAXPROCS=str(workers))
                cmd = launch + [str(pages), str(size), str(workers)]
                run = subprocess.run(cmd, env=env, capture_output=True, timeout=45)
                expected = (2, b'') if score is None else (0, f'{score}\n'.encode())
                if (run.returncode, run.stdout) != expected or run.stderr:
                    raise RuntimeError(f'{cmd} expected {expected}, got {run}')
        if not pmd:
            continue
        image = work / target
        subprocess.run([compiler, '-target', target, '-cpu', 'base', '-Fu', units,
                        '-o', image, source], check=True, timeout=90)
        check_startup(image)
        sparse = sparse_addresses(image)
        for large in (False, True):
            check_image(launch + [str(image)], large, sparse)
        if pmd == 2097152:
            check_image(launch + [str(image)], True, sparse, bulk=True)
            dense = work / f'{target}-growth'
            subprocess.run([compiler, '-target', target, '-cpu', 'base', '-Fu', units,
                            '-o', dense, growth], check=True, timeout=90)
            for workers in (1, 4):
                check_growth(launch + [str(dense)], pmd, workers)
        timer = work / f'{target}-timer'
        subprocess.run([compiler, '-target', target, '-cpu', 'base', '-Fu', units,
                        '-o', timer, timer_source], check=True, timeout=90)
        check_image(launch + [str(timer)], False)


def main():
    if len(sys.argv) != 4:
        raise SystemExit('usage: check_heap_hugepages.py compiler builddir qemu')
    compiler, sdk, qemu = (Path(arg).resolve() for arg in sys.argv[1:])
    pmd_file = Path('/sys/kernel/mm/transparent_hugepage/hpage_pmd_size')
    pmd = int(pmd_file.read_text()) if pmd_file.exists() else 0
    with TemporaryDirectory(prefix='heap-hugepages-', dir=sdk) as folder:
        check(compiler, sdk, Path(folder), qemu, pmd)
    print('parallel string copies and release checked on amd64 and arm64')
    if pmd:
        print('THP policy of heap chunks, timer and static runtime storage checked on amd64 and arm64')
    else:
        print('heap huge-page policy: skipped, Linux THP unavailable')


if __name__ == '__main__':
    main()
