# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check exact data, compiler inputs and independent deployed binaries."""
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile


UNIT = """unit pageunit;
interface
const Page = {$includetext 'long.txt'};
function Intro: string;
implementation
const Header: string = {$INCLUDETEXT '../assets/it''s here.txt'};
function Intro: string;
begin Result := Header; end;
end.
"""
MAIN = """program checktext;
uses pageunit;
const
  Empty: string = {$includetext 'empty'};
  Lines = '['{$includetext 'lines'}#0']';
  Again = {$includetext 'lines'};
  {$ifdef NEVER_READ}
  Ignored = {$includetext 'absent'};
  {$endif}
  {$ifdef CPUAARCH64}
  Target = {$includetext 'arm64'};
  {$else}
  Target = {$includetext 'amd64'};
  {$endif}
function Deep(const S: string; Level: Integer): string;
var pad: array[0..1023] of Byte;
begin
  pad[Level] := Byte(Level);
  if Level = 0 then
  begin
    GcCollect;
    Result := S;
  end
  else Result := Deep(S, Level-1);
  if pad[Level] <> Level then Halt(2);
end;
var h: future of string;
begin
  if Length(Empty) <> 0 then Halt(3);
  h := pas Deep(Page, 64);
  Yield;
  Write(Intro, Lines, Again, Target, Await(h));
end.
"""
PAYLOAD = (b"{$error data only} // 'quoted' \0\r\n" + bytes(range(256)) * 500)[:128000]
HEADER = '€ π café\n'.encode()
LINES = b'\xef\xbb\xbfone\r\ntwo\nthree\x00\xff'


def run(args, cwd, ok=True, ps=1):
    env = dict(os.environ, LC_ALL='C', PASLANG_MAXPROCS=str(ps))
    result = subprocess.run(args, cwd=cwd, env=env, timeout=90, capture_output=True)
    if ok and result.returncode:
        raise RuntimeError((args, result.returncode, result.stderr[:800]))
    return result


def verify(cwd, report, paths, excluded=()):
    for path in paths:
        raw = path.read_bytes()
        line = hashlib.sha256(raw).hexdigest().encode() + b'  ' + os.fsencode(path)
        if report.splitlines().count(line) != 1:
            raise RuntimeError(('build input', path, report[:500]))
    for path in excluded:
        if os.fsencode(path) in report:
            raise RuntimeError(('inactive file in report', path))
    (cwd / 'inputs').write_bytes(report)
    run(['sha256sum', '--check', '--strict', 'inputs'], cwd)


def build(root, cc, runner, target, extended):
    src = root / 'src'
    out = root / 'bin'
    for d in (src, out, root / 'assets'):
        d.mkdir(parents=True)
    other = 'amd64' if target == 'arm64' else 'arm64'
    header = root / 'assets' / "it's here.txt"
    data = src / 'long.txt'
    data.write_bytes(PAYLOAD)
    header.write_bytes(HEADER)
    (src / 'empty').write_bytes(b'')
    (src / 'lines').write_bytes(LINES)
    (src / target).write_bytes(target.encode())
    (root / 'long.txt').write_bytes(b'wrong directory')
    (src / 'pageunit.paslang').write_text(UNIT)
    (src / 'checktext.paslang').write_text(MAIN)
    common = [*cc, '-trimpath', '.', '-build-inputs', '-Fu', 'bin']
    unit = [*common, '-c', '-o', 'bin/pageunit', 'src/pageunit.paslang']
    link = [*common, '-o', 'bin/checktext', 'src/checktext.paslang']
    unit_report = run(unit, root).stdout
    verify(root, unit_report, [data, src / '..' / 'assets' / header.name])
    app_report = run(link, root).stdout
    verify(root, app_report, [src / 'empty', src / 'lines', src / target],
           [src / other, src / 'absent'])
    image = out / 'checktext'
    files = {f.name: f.read_bytes() for f in out.iterdir() if f.suffix != '.link'}
    expected = HEADER + b'[' + LINES + b'\0]' + LINES + target.encode()
    value = PAYLOAD
    if extended:
        # Keep the name, length and timestamps. The original manifest must go stale.
        stat = data.stat()
        value = PAYLOAD[:-1] + bytes([PAYLOAD[-1] ^ 1])
        data.write_bytes(value)
        os.utime(data, ns=(stat.st_atime_ns, stat.st_mtime_ns))
        (root / 'inputs').write_bytes(unit_report)
        stale = run(['sha256sum', '--check', '--strict', 'inputs'], root, False)
        if stale.returncode != 1 or b'long.txt: FAILED' not in stale.stdout:
            raise RuntimeError('missed resource change')
        updated = run(unit, root).stdout
        verify(root, updated, [data])
        if (out / 'pageunit.pi').read_bytes() == files['pageunit.pi']:
            raise RuntimeError('unchanged exported interface')
        run(link, root)
        if image.read_bytes() == files['checktext']:
            raise RuntimeError('unchanged executable')
        (src / 'bundle.paslang').write_text('package bundle; contains pageunit; end.\n')
        report = run([*common, '-install', 'installed', 'src/bundle.paslang'], root).stdout
        verify(root, report, [data, src / '..' / 'assets' / header.name])
        if (root / 'installed/pageunit.pi').read_bytes() != (out / 'pageunit.pi').read_bytes():
            raise RuntimeError('package used the wrong input')
    for f in (data, header, src / 'empty', src / 'lines', src / target, root / 'long.txt'):
        f.unlink()
    for ps in (1, 4):
        result = run([*runner, image], root, ps=ps)
        if result.stdout != expected + value or result.stderr:
            raise RuntimeError(('deployed bytes', ps, len(result.stdout), result.stderr[:400]))
    return files


def access(root, cc, runner):
    # A length-only reference needs no copy of the payload in the binary.
    data = root / 'table'
    data.write_bytes(PAYLOAD)
    src = root / 'access.paslang'
    src.write_text("""program access;
const T = {$includetext 'table'};
begin WriteLn(Length(T)); end.
""")
    image = root / 'bin/access'
    build = [*cc, '-o', image, src]
    run(build, root)
    if PAYLOAD in image.read_bytes() or run([*runner, image], root).stdout != b'128000\n':
        raise RuntimeError('length-only literal')

    # A single loop crosses many runs. Try both edges of an offset
    # index and keep the first failing index in the diagnostic.
    src.write_text("""program access;
uses paslib;
const T = {$includetext 'table'};
function Sum(first, last: Integer): Integer;
var i, total: Integer;
begin
  total := 0;
  for i := first to last do total := total + Ord(T[i+1]);
  Result := total;
end;
function CheckReader: Boolean;
var s: string; i, fd, next: Integer;
begin
  fd := FileOpen('table');
  if fd < 0 then Halt(4);
  FileClose(fd);
  for i := 1 to 32 do
  begin
    if (ReadRegularFile('table', Length(T), s) <> 0) or (s <> T) then Halt(5);
    if (ReadRegularFile('table', Length(T)-1, s) <> -27) or (s <> '') then Halt(6);
    if (ReadRegularFile('.', 10, s) <> -22) or (s <> '') then Halt(7);
    if (ReadRegularFile('table', -1, s) <> -22) or (s <> '') then Halt(8);
  end;
  next := FileOpen('table');
  if next <> fd then Halt(9);
  FileClose(next);
  Result := True;
end;
var h: future of Boolean;
begin
  if ParamStr(1) = 'low' then WriteLn(Sum(-1, 0))
  else if ParamStr(1) = 'high' then WriteLn(Sum(0, Length(T)))
  else begin
    h := pas CheckReader;
    Yield;
    GcCollect;
    if not Await(h) then Halt(10);
    WriteLn(Sum(0, Length(T)-1));
  end;
end.
""")
    run(build, root)
    if int(run([*runner, image], root).stdout) != sum(PAYLOAD):
        raise RuntimeError('indexed bytes')
    for arg, index in [('low', 0), ('high', 128001)]:
        result = run([*runner, image, arg], root, False)
        diagnostic = f'index {index} out of range [1..128000]'.encode()
        if not result.returncode or diagnostic not in result.stderr:
            raise RuntimeError((arg, result))


def errors(root, cc):
    (root / 'directory').mkdir()
    os.mkfifo(root / 'fifo')
    with (root / 'large').open('wb') as f:
        f.truncate(16777217)
    (root / 'unreadable').write_text('private')
    (root / 'unreadable').chmod(0)
    cases = [("'missing'", 'cannot read'), ("'directory'", 'cannot read'),
             ("'fifo'", 'cannot read'), ("'large'", 'exceeds 16777216'),
             ('', 'expects one'), ("''", 'expects one'), ("'/abs'", 'expects one'),
             ("'a' 'b'", 'expects one'), ('plain', 'expects one'),
             ("'bad\nname'", 'expects one'), ("'bad", 'expects one')]
    if os.geteuid() != 0:
        cases.append(("'unreadable'", 'cannot read'))
    bad = root / 'bad.paslang'
    bad.write_text("program bad;\nconst S = {$includetext 'missing'};\nbegin end.\n")
    if b"['missing'] @2:11" not in run([*cc, '--lex', bad], root).stdout:
        raise RuntimeError('lexical dump')
    bad.write_text("program bad;\nconst S = {$includetext 'missing'")
    result = run([*cc, '-o', 'bin/bad', bad], root, False)
    if result.returncode != 1 or b'unterminated includetext at 2' not in result.stderr:
        raise RuntimeError(('unterminated', result))
    for arg, diagnostic in cases:
        bad.write_text(
            "program bad;\nconst S = {$includetext " + arg + "};\nbegin Write(S); end.\n")
        result = run([*cc, '-build-inputs', '-o', 'bin/bad', 'bad.paslang'], root, False)
        if (result.returncode != 1 or result.stdout or diagnostic.encode() not in result.stderr
                or b'2:11' not in result.stderr or b'bad.paslang' not in result.stderr
                or list((root / 'bin').glob('bad*'))):
            raise RuntimeError((arg, result))


def check(compiler, units, target, qemu=None):
    for cpu in ('base', 'max' if qemu else 'native'):
        with tempfile.TemporaryDirectory(dir=units) as tmp:
            root = Path(tmp).resolve()
            runner = [Path(qemu).resolve(), '-cpu', 'cortex-a53' if cpu == 'base' else 'max'] if qemu else []
            cc = [Path(compiler).resolve(), '-Fu', Path(units).resolve(), '-target', target,
                  '-cpu', cpu, '-tune', 'generic']
            first = build(root / 'one', cc, runner, target, cpu == 'base')
            if cpu == 'base':
                second = build(root / 'other directory', cc, runner, target, False)
                if first != second:
                    raise RuntimeError(('nondeterministic', [k for k in first if first[k] != second.get(k)]))
                errors(root / 'one', cc)
            access(root / 'one', cc, runner)
            print(f'ok includetext {target} {cpu} exact bytes after removal')


if __name__ == '__main__':
    check(*sys.argv[1:])
