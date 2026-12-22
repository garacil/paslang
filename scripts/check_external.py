# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check optional dynamic linking, C call frames and scheduler progress."""

from pathlib import Path
import os
import platform
import re
import subprocess
import sys
import tempfile


def run(argv, *, env=None, fail=False):
    p = subprocess.run(argv, capture_output=True, timeout=90, env=env, text=True)
    if (p.returncode != 0) != fail:
        raise RuntimeError(f'{argv} returned {p.returncode}\n{p.stdout}{p.stderr}')
    return p.stderr if fail else p.stdout


def check(compiler, units, qemu, arch, directory):
    cross = arch == 'arm64' and platform.machine() not in ('arm64', 'aarch64')
    cc = 'aarch64-linux-gnu-gcc' if cross else 'cc'
    root = Path(os.getenv('PASLANG_ARM64_SYSROOT', '/usr/aarch64-linux-gnu'))
    runner = [qemu, '-L', root, '-E', 'LD_LIBRARY_PATH=' + str(directory)] if cross else []
    fixture = directory / 'libfixture.so'
    run([cc, '-Wall', '-Wextra', '-O2', '-pthread', '-fPIC', '-shared',
         'testdata/external_fixture.c', '-o', fixture])
    if cross:
        sqlite = root / 'lib/libsqlite3.so.0'
        if not sqlite.is_file():
            amalg = Path(__file__).resolve().parents[1] / 'docs/ref/sqlite/amalg'
            source = amalg / 'sqlite-amalgamation-3540100/sqlite3.c'
            if not source.is_file():
                raise RuntimeError(f'Provide either {sqlite} or {source} for the arm64 test')
            run([cc, '-shared', '-fPIC', '-Wl,-soname,libsqlite3.so.0',
                 source, '-o', directory / sqlite.name, '-lpthread', '-ldl', '-lm'])

    def execute(program, procs, *args):
        env = dict(os.environ, PASLANG_MAXPROCS=str(procs), EXTERNAL_CHECK='ready')
        if not cross:
            env['LD_LIBRARY_PATH'] = str(directory)
        return run([*runner, program, *args], env=env)

    def verify_elf(image, *libraries):
        elf = run(['readelf', '-Wld', image])
        interp = '/lib/ld-linux-aarch64.so.1' if arch == 'arm64' else '/lib64/ld-linux-x86-64.so.2'
        if libraries:
            assert f'Requesting program interpreter: {interp}' in elf and 'BIND_NOW' in elf, elf
            for lib in libraries:
                assert f'[{lib}]' in elf, elf
        else:
            assert 'INTERP' not in elf and 'DYNAMIC' not in elf and 'NEEDED' not in elf, elf

    def build(src, name, *flags, fail=False):
        image = directory / name
        output = run([compiler, '-target', arch, '-cpu', cpu, '-Fu', directory, '-Fu', units,
                      '-Fl', directory, *flags, '-o', image, src], fail=fail)
        if fail:
            return output
        if '-build-inputs' in flags:
            assert str(fixture) in output and 'crt1.o' in output, output
            for line in output.splitlines():
                assert not line.endswith('  ' + str(image) + '.o'), line
        return image

    for cpu in ('base', 'max' if cross else 'native'):
        build('testdata/externalunit.paslang', 'externalunit', '-c')
        control = build('testdata/hello.paslang', 'control')
        verify_elf(control)
        assert execute(control, 1) == 'hello world\n'
        # Sample M0 before spawning. Vary the size of the initial stack
        # and exercise both direct calls and the checked wrapper.
        stack = directory / 'stack.paslang'
        stack.write_text("program stacktest; function callOffset: Int32; cdecl; "
                         "external 'libfixture.so'; begin WriteLn(callOffset()) end.\n")
        for flags in ([], ['-checkptr']):
            probe = build(stack, 'callstack', *flags)
            for size in (0, 1536, 4095):
                offset, final = execute(probe, 1, 'x' * size).splitlines()
                assert final == 'C finalization'
                assert int(offset) % 16 == 0, (arch, cpu, flags, offset)
                if arch == 'amd64':
                    assert int(offset) == 3200, (arch, cpu, flags, offset)
        # Neither the source of the unit nor a local declaration is required.
        indirect = directory / 'indirect.paslang'
        indirect.write_text("program indirect; uses externalunit; begin "
                            "WriteLn(CLength(PChar('check')), ' ', Norm(3, 4):0:1) end.\n")
        image = build(indirect, 'indirect')
        verify_elf(image, 'libc.so.6', 'libm.so.6')
        assert execute(image, 1) == '5 5.0\n'
        image = build('testdata/external.paslang', 'external', '-build-inputs')
        verify_elf(image, 'libfixture.so', 'libm.so.6', 'libc.so.6')
        for workers in (1, 4):
            got = execute(image, workers, 'hello')
            assert got == 'C scalars\nC workers 12\nC finalization\n', got
        # Match the generated adapter only for private reductions. Changing
        # inputs and shared accumulators must still return after each call.
        for flags in (['-inline', '0'], [], ['-checkptr']):
            folds = build('testdata/externalfold.paslang', 'folds', *flags)
            asm = folds.with_suffix('.s').read_text()
            if flags:
                for name in ('sum', 'countneg', 'unavailable', 'vary', 'sharedsum'):
                    label = f'p_f.0_{len(name)}_{name}:'
                    body = asm.split(label, 1)[1].split('.cfi_endproc', 1)[0]
                    chosen = '-checkptr' not in flags and name in ('sum', 'countneg', 'unavailable')
                    assert ('pcfold.' in body) == chosen, (arch, cpu, name, flags)
            for procs in (1, 4):
                assert execute(folds, procs) == 'folds\nC finalization\n'
        print(f'ok foreign reductions {arch} {cpu} roots, signals, handoff and fallback')

        # The same ABI stress, now with only the test library optional.
        source = directory / 'optionalstress.paslang'
        source.write_text(Path('testdata/external.paslang').read_text().replace(
            "external 'libfixture.so';", "external 'libfixture.so' optional;"))
        stress = build(source, 'optionalstress')
        verify_elf(stress, 'libm.so.6', 'libc.so.6')
        assert '[libfixture.so]' not in run(['readelf', '-Wd', stress])
        for procs in (1, 4):
            assert execute(stress, procs, 'hello') == 'C scalars\nC workers 12\nC finalization\n'

        # Compile and link without the shared object. The same executable
        # must cope with a missing library, an absent member and a hit.
        hidden = fixture.with_suffix('.hidden')
        fixture.rename(hidden)
        try:
            build('testdata/optionalunit.paslang', 'optionalunit', '-c')
            optional = build('testdata/optionalexternal.paslang', 'optionalexternal')
            verify_elf(optional, 'libc.so.6')
            dyn = run(['readelf', '-Wd', optional])
            assert 'libfixture.so' not in dyn and 'libMissingPaslang.so' not in dyn
            absent = 'unavailable external libMissingPaslang.so strlen\n'
            for procs in (1, 4):
                assert execute(optional, procs) == 'cpu\n' + absent
            only = directory / 'only.paslang'
            only.write_text('program only; uses optionalunit; begin '
                            'if ExternalAvailable(Wide) then WriteLn(Wide(7)) end.\n')
            client = build(only, 'only')
            verify_elf(client, 'libc.so.6')
            assert execute(client, 1) == ''
        finally:
            hidden.rename(fixture)
        assert execute(client, 1) == '7\nC finalization\n'
        for procs in (1, 4):
            assert execute(optional, procs) == '42\n' + absent + 'C finalization\n'
        print(f'ok optional imports {arch} {cpu} CPU fallback, unit, GC, errors and blocking calls')
        query = build('scripts/bench/external/query.paslang', 'query')
        verify_elf(query, 'libsqlite3.so.0', 'libc.so.6')
        got = execute(query, 1, 'one')
        assert re.fullmatch(r'2098176 [0-9]+\n', got), got
        short = build('scripts/bench/external/short/query.paslang', 'short')
        verify_elf(short, 'libsqlite3.so.0', 'libc.so.6')
        for image in (short, build('scripts/bench/external/optional/lookup.paslang', 'lookup')):
            main = image.with_suffix('.s').read_text().split('pas_main:', 1)[1]
            assert 'pcfold.' in main.split('.cfi_endproc', 1)[0], (arch, cpu, image)
            adapter = main.split('.pushsection .text.pcfold.', 1)[1].split('.popsection', 1)[0]
            align = 6 if arch == 'amd64' else 5
            assert f'.p2align {align}\n' in adapter, (arch, cpu, image)
        work = query.with_suffix('.s').read_text().split('p_f.0_4_work:', 1)[1]
        assert work.split('.cfi_endproc', 1)[0].count('rt_ccall') == 6, (arch, cpu)
        for args, count in ((['one'], 1), ([], 1000000)):
            got = execute(short, 1, *args)
            assert re.fullmatch(rf'{count} [0-9]+\n', got), got
        print(f'ok external {arch} {cpu} libc libm libsqlite3 and 12 blocking calls')

    for declaration in (
        "procedure f; begin end;",
        "function f: Int32; cdecl; external 'libc.so.6' name 'getpid';",
        "var f: Pointer;",
    ):
        bad = directory / 'querybad.paslang'
        bad.write_text('program bad; ' + declaration + ' begin WriteLn(ExternalAvailable(f)) end.\n')
        assert 'needs an optional external routine' in build(bad, 'bad', fail=True)

    bad = directory / 'overloaded.paslang'
    bad.write_text("program bad;\n"
                   "function F(i: Integer): Integer; cdecl; overload; external 'fixture' optional;\n"
                   "function F(i,j: Integer): Integer; cdecl; overload; external 'fixture' optional;\n"
                   "begin WriteLn(ExternalAvailable(F)) end.\n")
    assert 'needs an unambiguous routine name' in build(bad, 'bad', fail=True)

    for declaration, diagnostic in (
        ("procedure f; cdecl; external '-bad' optional;", 'invalid external library'),
        ("procedure f; cdecl; external 'c' name 'bad@symbol' optional;", 'invalid external function'),
        ("procedure f; external 'c';", 'declare cdecl'),
        ("procedure f(p: string); cdecl; external 'c';", 'C scalar'),
        ("type T = record x: Integer end; function f: T; cdecl; external 'c';", 'C scalar'),
        ("procedure f(var b: Boolean); cdecl; external 'c';", 'CBool'),
        ("procedure f; cdecl; external '-bad';", 'invalid external library'),
        ("procedure f; cdecl; external 'c' name 'bad@symbol';", 'invalid external function'),
        ("procedure f; cdecl; external 'libMissingPaslang.so';", 'libMissingPaslang.so'),
        ("procedure f; cdecl; external 'c' name 'NoSuchPaslangSymbol';", 'NoSuchPaslangSymbol'),
    ):
        bad = directory / 'bad.paslang'
        bad.write_text('program bad; ' + declaration + ' begin f() end.\n')
        message = build(bad, 'bad', fail=True)
        assert diagnostic in message, message


if __name__ == '__main__':
    compiler, units, qemu, arch = sys.argv[1:]
    with tempfile.TemporaryDirectory(dir=units, prefix='external-') as tmp:
        check(compiler, units, qemu, arch, Path(tmp).resolve())
