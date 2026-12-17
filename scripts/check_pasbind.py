# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Generate and execute a unit outside the source tree on each target."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile


HEADER = """#include "common.h"
#include <stdint.h>
#ifdef TEST_ENABLE
#define MAGIC 0x1234U
#define MASK (-31)
#define OLD 91
#undef OLD
#define NOT_LITERAL (MAGIC + 1)
enum Level { LOWEST = -2, NEXT_LEVEL, HIGHER = 30 };
typedef struct {
    uint8_t tag;
    int32_t type;
    double xy[2];
    const char *label;
} Point;
typedef struct Box Box;
typedef unsigned int flags_t;
extern int read(Point *value, const char *name);
long Sum(int a, int b);
long sum(int a, int b);
Box *box_open(flags_t);
void box_close(Box *);
_Bool box_valid(const Box *);
int box_scale(Point *, flags_t);
int box_layout(unsigned long, unsigned long, unsigned long);
#endif
"""
LIBRARY = """#include "api.h"
#include <stddef.h>
#include <string.h>
struct Box { unsigned value; };
static struct Box one;
Box *box_open(flags_t n) { one.value = n; return &one; }
void box_close(Box *p) { p->value = 0; }
_Bool box_valid(const Box *p) { return p && p->value == MAGIC; }
int box_scale(Point *p, flags_t n) { p->xy[1] *= n; return p->type; }
int box_layout(unsigned long size, unsigned long off1, unsigned long off2) {
    return size == sizeof(Point) && off1 == offsetof(Point, type)
        && off2 == offsetof(Point, label);
}
int read(Point *p, const char *s) {
    return strcmp(s, "binding") == 0 && p->tag == 42 && p->xy[1] == 9;
}
long Sum(int a, int b) { return (long)a + b; }
long sum(int a, int b) { return (long)a - b; }
"""
CLIENT = """program checkbinding;
uses customapi;
var x: TPoint; b: Pointer;
begin
  if (LOWEST <> -2) or (NEXT_LEVEL <> -1) or (HIGHER <> 30) or (MASK <> -31) then Halt(1);
  if box_layout(SizeOf(TPoint), Integer(@x.c_type)-Integer(@x),
     Integer(@x.label)-Integer(@x)) <> 1 then Halt(2);
  b := box_open(MAGIC);
  if not box_valid(b) then Halt(3);
  box_close(b);
  if box_valid(b) then Halt(4);
  x.tag := 42;
  x.c_type := -7;
  x.xy[1] := 4.5;
  if box_scale(@x, 2) <> -7 then Halt(5);
  if c_read(@x, PChar('binding')) <> 1 then Halt(6);
  if (Sum(19, 3) <> 22) or (c_sum(19, 3) <> 16) then Halt(7);
  WriteLn('ok binding');
end.
"""


def verify(tool, compiler, units, target, runner, work):
    env = dict(os.environ, LC_ALL='C', LANGUAGE='C')
    env.pop('PASLANG_LIB', None)

    def call(args, *, fail=False, environment=env):
        result = subprocess.run(args, cwd=work, capture_output=True, timeout=120,
                                text=True, env=environment)
        if (result.returncode != 0) != fail:
            raise RuntimeError(f'{args} returned {result.returncode}\n{result.stdout}{result.stderr}')
        return result

    def bind(*args, **kwargs):
        return call([*runner, tool, *args], **kwargs)

    assert 'Usage: pasbind' in bind('--help').stdout
    assert bind('--version').stdout.startswith('pasbind (paslang) ')
    assert 'INTERP' not in call(['readelf', '-l', tool]).stdout
    inc = work / 'header files'
    inc.mkdir()
    (inc / 'common.h').write_text('#define NOT_LOCAL 34\nint from_include(int);\n')
    (work / 'api.h').write_text(HEADER)
    (work / 'library.c').write_text(LIBRARY)
    (work / 'client.paslang').write_text(CLIENT)
    base = ['-unit', 'customapi', '-lib', 'libbindcheck.so']
    flags = ['-I', inc, '-DTEST_ENABLE=1', '-U', 'UNUSED']
    args = [*base, *flags, 'api.h']
    probe = bind('-strict', *args)
    assert '0 skipped' in probe.stderr and not probe.stdout
    path = work / 'customapi.paslang'
    source = path.read_text()
    assert f'GNU/Linux {target}' in source
    assert 'from_include' not in source and 'NOT_LOCAL' not in source
    assert 'OLD =' not in source and 'NOT_LITERAL' not in source
    assert "name 'read'" in source and "name 'sum'" in source
    assert 'file already exists' in bind(*args, fail=True).stderr
    assert path.read_text() == source
    assert bind(*args, '-o', '-').stdout == source
    subset = bind('-unit', 'subset', '-lib', 'c', '-prefix', 'box_', '-o', '-',
                  *flags, '-target', target, 'api.h').stdout
    assert 'unit subset;' in subset and 'box_scale' in subset and 'function Sum' not in subset
    (work / 'lengths.h').write_text('#include <stddef.h>\nsize_t strlen(const char *text);\n')
    lengths = bind('-strict', '-unit', 'textapi', '-lib', 'libc.so.6', '-o', '-', 'lengths.h')
    assert "function strlen(a1: PChar): CULong; cdecl; external 'libc.so.6';" in lengths.stdout
    cc = 'aarch64-linux-gnu-gcc' if runner else 'cc'
    call([cc, '-shared', '-fPIC', '-O2', '-I', inc, '-DTEST_ENABLE', 'library.c',
          '-o', 'libbindcheck.so'])
    compile_args = [compiler, '-target', target, '-cpu', 'base', '-Fu', work, '-Fu', units]
    call([*compile_args, '-c', '-o', work / 'customapi', path])
    path.unlink()
    call([*compile_args, '-Fl', work, '-o', 'client', 'client.paslang'])
    lib = {'LD_LIBRARY_PATH': str(work)}
    if runner:
        root = os.getenv('PASLANG_ARM64_SYSROOT', '/usr/aarch64-linux-gnu')
        got = call([*runner, '-L', root, '-E', 'LD_LIBRARY_PATH=' + str(work), './client'])
    else:
        got = call(['./client'], environment=dict(env, **lib))
    assert got.stdout == 'ok binding\n'
    for invalid in ([], ['-unit', 'bad-name', '-lib', 'test'], ['-unit', 'begin', '-lib', 'c'],
                    ['-unit', 'a', '-lib', '-unsafe'], [*base, '-target', 'other']):
        assert bind(*invalid, *flags, 'api.h', fail=True).stderr
    assert bind(*base, 'missing.h', fail=True).stderr
    (work / 'bad.h').write_text('void broken( ;\n')
    assert bind(*base, 'bad.h', fail=True).stderr
    assert not path.exists()
    (work / 'subset.h').write_text(
        'struct Packed { unsigned flags:3; };\n'
        'struct Mixed { void *p[2]; long double value; };\n'
        'struct Outer { char c; struct Mixed value; };\n'
        'typedef struct { int a; } Val;\n'
        'int by_value(Val);\nint callbacks(void (*cb)(int));\n'
        'int variadic(int, ...);\nextern int global;\nvoid usable(void);\n')
    partial = bind(*base, '-o', '-', 'subset.h')
    assert 'procedure usable;' in partial.stdout and 'TVal = record' in partial.stdout
    for name in ('Packed', 'Mixed', 'Outer', 'by_value', 'callbacks', 'variadic', 'global'):
        assert 'skipped ' + name in partial.stderr and name not in partial.stdout
    assert 'incomplete binding' in bind(*base, '-strict', 'subset.h', fail=True).stderr
    assert not path.exists()
    print(f'ok pasbind {target} names, preprocessing, C layout, calls and diagnostics')


if __name__ == '__main__':
    tool, compiler, units, target, *runner = sys.argv[1:]
    with tempfile.TemporaryDirectory(dir=units, prefix='pasbind-') as tmp:
        verify(Path(tool).resolve(), Path(compiler).resolve(), Path(units).resolve(),
               target, [Path(x).resolve() for x in runner], Path(tmp).resolve())
