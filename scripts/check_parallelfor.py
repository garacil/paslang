# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check team reuse, the join, nested and competing loops and invalid headers."""
import os
from pathlib import Path
import subprocess
import sys

BAD = [
    ('i := 1 to 5 do i := 0', 'const parameter'),
    ('i, slot := 1 to 3 do Inc(slot)', 'const parameter'),
    ('i, I := 1 to 8 do WriteLn(i)', 'duplicate identifier'),
    ('i := 2.5 to 4 do WriteLn(i)', 'takes an integer'),
    ('i := 2 to 4 chunk True do WriteLn(i)', 'takes an integer'),
    ("i := 2 to 4 spin 'invalid' do WriteLn(i)", 'takes an integer'),
    ('i := 1 to 4 do break', 'break not in loop'),
    ('i := 1 to 4 do continue', 'continue not in loop'),
    ('i := 1 to 4 workers 1.5 do WriteLn(i)', 'takes an integer'),
    ('i := 1 to 4 workers 3 workers 4 do WriteLn(i)', 'syntax error'),
]


def check_delivery(cmd, runner, folder, target, env):
    """Hold idle threads just before waitv until the broadcast has returned."""
    arm = target == 'arm64'
    prefix = 'aarch64-linux-gnu-' if arm else ''
    exe = folder / ('delivery-' + target)
    source = exe.with_suffix('.paslang')
    source.write_text("""program delivery;
var turn, i: Integer; visited: array[0..7] of Integer;
begin
  for turn := 1 to 32 do
  begin
    Sleep(3);
    parallel for k,s := 0 to 7 workers 8 spin 0 do
      if (s <> k) or (AtomicAdd(@visited[s], 1) <> turn) then Halt(2);
    for i := 0 to 7 do if visited[i] <> turn then Halt(3);
  end;
  WriteLn('ok');
end.
""")
    env = dict(env, PASLANG_MAXPROCS='8')
    subprocess.run([*cmd[:-1], exe, source], check=True, env=env)
    text = exe.with_suffix('.s').read_text()
    link = exe.with_suffix('.link').read_text().splitlines()
    call = '  mov x8, #449\n  svc #0' if arm else '  movl $449, %eax\n  syscall'
    for needle in (call, '.del_unlock:\n', 'rt_exit:\n'):
        if text.count(needle) != 1:
            raise RuntimeError(f'{exe}: missing or ambiguous {needle!r}')

    # Leave ordinary wakes (1) alone. For a direct handoff (2), force
    # the kernel to see the changed private word after the common wake.
    # Require at least one such handoff, even on an emulator without waitv.
    # Linux queues the addresses one at a time. A private-first wait
    # missed the shared wake between registrations on one CPU. Check
    # the actual vector, including the private address in slot two.
    gate = """  adrp x9, rt_teamnote
  add x9, x9, :lo12:rt_teamnote
  ldr x10, [sp, #8]
  cmp x9, x10
  b.ne .Lbad_vector
  add x9, x21, #48
  ldr x10, [sp, #32]
  cmp x9, x10
  b.eq .Lvalid_vector
.Lbad_vector:
  mov x0, #46
  b rt_exit
.Lvalid_vector:
  adrp x10, .Lsent
  add x10, x10, :lo12:.Lsent
  add x11, x21, #48
.Lgate:
  ldar w9, [x10]
  cbnz w9, .Lcheck
  ldar w9, [x11]
  cmp w9, #1
  b.ne .Lgate
  b .Ltest_call
.Lcheck:
  ldar w9, [x11]
  cmp w9, #2
  b.ne .Ltest_call
  adrp x10, .Lseen
  str w9, [x10, :lo12:.Lseen]
.Ltest_call:
""" if arm else """  leaq rt_teamnote(%rip), %rax
  cmpq %rax, 8(%rsp)
  jne .Lbad_vector
  leaq 48(%r13), %rax
  cmpq %rax, 32(%rsp)
  je .Lgate
.Lbad_vector:
  movl $46, %edi
  jmp rt_exit
.Lgate:
  cmpl $0, .Lsent(%rip)
  jne .Lcheck
  cmpl $1, 48(%r13)
  jne .Lgate
  jmp .Ltest_call
.Lcheck:
  cmpl $2, 48(%r13)
  jne .Ltest_call
  movl $2, .Lseen(%rip)
.Ltest_call:
"""
    sent = """  adrp x9, .Lsent
  add x9, x9, :lo12:.Lsent
  mov w10, #1
  stlr w10, [x9]
""" if arm else '  movl $1, .Lsent(%rip)\n'
    verify = """  cbnz x0, .Lexitok
  adrp x9, .Lseen
  ldr w9, [x9, :lo12:.Lseen]
  cbnz w9, .Lexitok
  mov x0, #45
.Lexitok:
""" if arm else """  testq %rdi, %rdi
  jne .Lexitok
  cmpl $0, .Lseen(%rip)
  jne .Lexitok
  movl $45, %edi
.Lexitok:
"""
    race = text.replace(call, gate + call).replace('.del_unlock:\n', sent + '.del_unlock:\n')
    race = race.replace('rt_exit:\n', 'rt_exit:\n' + verify)
    race += '\n.bss\n.balign 8\n.Lsent:\n  .quad 0\n.Lseen:\n  .quad 0\n'
    # Stop the first broadcast before it assigns any worker. Let an
    # idle thread exhaust the bounded retry on the odd generation and
    # reach the scheduler lock. A retry that sleeps on the odd value
    # would wait forever, since completion issues no second wake.
    hold = """  adrp x10, .Lsent
  add x10, x10, :lo12:.Lsent
  add x11, x21, #48
.Lhold:
  ldar w9, [x10]
  cbnz w9, .Lgo
  ldar w9, [x11]
  cbz w9, .Lhold
.Lgo:
""" if arm else """  cmpl $0, .Lsent(%rip)
  jne .Lgo
  cmpl $0, 48(%r13)
  je .ml_vwait
.Lgo:
"""
    wait = """  adrp x9, .Lseen
  add x9, x9, :lo12:.Lseen
.Lpending:
  ldar w10, [x9]
  cbz w10, .Lpending
""" if arm else """.Lpending:
  cmpl $0, .Lseen(%rip)
  je .Lpending
"""
    retry = '  cbnz w10, .ml_vbusy\n' if arm else '  jnz .ml_vbusy\n'
    for needle in ('.ml_vwait:\n', '.del_more:\n', retry):
        if text.count(needle) != 1:
            raise RuntimeError(f'{exe}: missing or ambiguous {needle!r}')
    pending = text.replace('.ml_vwait:\n', '.ml_vwait:\n' + hold)
    pending = pending.replace('.del_more:\n', '.del_more:\n' + sent + wait)
    pending = pending.replace(retry, retry + sent.replace('.Lsent', '.Lseen'))
    pending = pending.replace('rt_exit:\n', 'rt_exit:\n' + verify)
    pending += '\n.bss\n.balign 8\n.Lsent:\n  .quad 0\n.Lseen:\n  .quad 0\n'
    denied = text.replace(call, '  mov x0, #-38' if arm else '  movq $-38, %rax')
    for case, asm in [('before', race), ('pending', pending), ('enosys', denied)]:
        image = folder / f'{case}-{target}'
        image.with_suffix('.s').write_text(asm)
        obj = image.with_suffix('.o')
        subprocess.run([prefix + 'as', '-o', obj, image.with_suffix('.s')], check=True)
        changed = {str(exe): image, str(exe.with_suffix('.o')): obj}
        subprocess.run([prefix + 'ld', *(changed.get(s, s) for s in link)], check=True)
        run = subprocess.run([*runner, image], env=env, text=True, capture_output=True, timeout=60)
        if run.returncode or run.stdout != 'ok\n' or run.stderr:
            raise RuntimeError(f'{case} on {target}: {run}')


def check(compiler, native, arm, qemu):
    folder = native / 'parallelfor-tests'
    folder.mkdir(exist_ok=True)
    env = dict(os.environ, LC_ALL='C')
    for target, cpu in [('amd64', 'base'), ('amd64', 'native'),
                        ('arm64', 'base'), ('arm64', 'max')]:
        a64 = target == 'arm64'
        runner = [qemu, '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if a64 else []
        image = folder / f'{target}-{cpu}'
        cmd = [compiler, '-target', target, '-cpu', cpu, '-Fu',
               arm if a64 else native, '-o', image]
        subprocess.run([*cmd, 'testdata/parallelfor.paslang'], check=True, env=env)
        # Also oversubscribe a single CPU. Honor the explicit P limit
        # while disabling the team's active wait on that CPU (P787).
        one_cpu = ['taskset', '-c', str(min(os.sched_getaffinity(0)))]
        for ps, mask in [('1', []), ('2', []), ('4', []), ('4', one_cpu)]:
            env['PASLANG_MAXPROCS'] = ps
            run = subprocess.run([*mask, *runner, image, ps], capture_output=True,
                                 timeout=60, text=True, env=env)
            if run.returncode or run.stdout != 'ok\nchild\n' or run.stderr:
                raise RuntimeError(f'{image} with {ps} Ps: {run}')
        if cpu == 'base':
            check_delivery(cmd, runner, folder, target, env)
            # Verify link-time removal on both targets. A plain program
            # needs neither the team routine nor its scheduler entry.
            plain = folder / f'plain-{target}'
            subprocess.run([*cmd[:-1], plain, 'testdata/hello.paslang'], check=True, env=env)
            for binary, required in [(image, True), (plain, False)]:
                symbols = subprocess.check_output(['nm', binary], text=True, env=env)
                # Check the final addresses, including the linker's section
                # placement. Spinners read nproc while their caller updates nlive.
                addresses = {fields[2]: int(fields[0], 16)
                             for fields in map(str.split, symbols.splitlines())
                             if len(fields) == 3 and fields[1] == 'B'}
                if addresses['rt_allm'] % 128:
                    raise RuntimeError(f'{binary}: misaligned scheduler thread records')
                live = addresses['rt_nlive']
                if live % 128 or any(addresses[name] // 128 == live // 128
                                     for name in ('rt_nproc', 'rt_maing', 'rt_goidseq')):
                    raise RuntimeError(f'{binary}: rt_nlive shares scheduler storage')
                for name in ('rt_teamwake', 'rt_deliver', 'p_f.11_pasroutines14_pasparallelfor'):
                    if (f' {name}\n' in symbols) != required:
                        raise RuntimeError(f'{binary}: unexpected reachability of {name}')
            for index, (stmt, error) in enumerate(BAD):
                src = folder / f'bad-{target}-{index}.paslang'
                src.write_text(f'program refuse; begin parallel for {stmt}; end.\n')
                bad = subprocess.run([*cmd, src], capture_output=True,
                                     timeout=20, text=True, env=env)
                if bad.returncode != 1 or error not in bad.stderr:
                    raise RuntimeError(f'{src}: expected {error}, got {bad}')
    print('ok parallel for, persistent and competing teams, chunks, exceptions and diagnostics')


if __name__ == '__main__':
    check(*(Path(arg).resolve() for arg in sys.argv[1:]))
