#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.
# GPL version 3 or later. See COPYING.

"""Check register promotion in main and visibility of the counter's storage."""

from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

SHADOW = """function Shadow(Counter: Integer): Integer;
var Total: Integer;
  procedure Adjust(var Value: Integer);
  begin Inc(Value, Counter); end;
begin Total := 0; Adjust(Total); Result := Total; end;
"""
OBSERVE = """function Observe: Integer;
var Alias: Integer absolute Counter;
begin Result := Alias; end;
"""
PROGRAM = """program mainloop;
var counter, total: Integer;
    address: ^Integer;
{declarations}
begin
  counter := 1;
  total := 0;
  {setup}
  while counter <= 100 do
  begin
    total := total + counter;
    Inc(counter);
  end;
  WriteLn(total, ' ', {result});
end.
"""


def check(compiler, units, runner, target, cpu, directory):
    cases = [
        ('plain', '', '', 'counter', False),
        ('shadow', SHADOW, '', 'Shadow(counter)', False),
        ('observed', SHADOW + OBSERVE, '', 'Observe', True),
        ('address', SHADOW, 'address := @counter;', 'address^', True),
    ]
    for name, declarations, setup, result, reads_global in cases:
        source = PROGRAM.format(declarations=declarations, setup=setup, result=result)
        pas = directory / (name + '.paslang')
        exe = directory / (name + '-' + target + '-' + cpu)
        pas.write_text(source)
        subprocess.run([compiler, '-Fu', units, '-target', target, '-cpu', cpu,
                        '-inline', '0', '-o', exe, pas], check=True, timeout=90)
        out = subprocess.check_output([*runner, exe], timeout=30)
        if out != b'5050 101\n':
            raise ValueError(f'{exe}: unexpected output {out!r}')
        # Inspect the addition in main. Entry, exit and safepoint spills
        # can legitimately mention either global elsewhere in the function.
        line = source.splitlines().index('    total := total + counter;') + 1
        main = exe.with_suffix('.s').read_text().split('pas_main:\n', 1)[1]
        main = main.split('  .cfi_endproc', 1)[0]
        body = main.split(f'  .loc 1 {line}\n', 1)[1].split('  .loc ', 1)[0]
        if not re.search(r'^  add\w* ', body, re.M):
            raise ValueError(f'{exe}: missing loop addition\n{body}')
        if ('v_counter' in body) != reads_global or 'v_total' in body:
            raise ValueError(f'{exe}: wrong storage for loop operands\n{body}')


def main():
    compiler, build, qemu = [Path(arg).resolve() for arg in sys.argv[1:]]
    with TemporaryDirectory(prefix='main-globals-', dir=build) as temp:
        for target, cpu, units, runner in [
            ('amd64', 'base', build, []), ('amd64', 'native', build, []),
            ('arm64', 'base', build / 'a64', [qemu, '-cpu', 'cortex-a53']),
            ('arm64', 'max', build / 'a64', [qemu, '-cpu', 'max']),
        ]:
            check(compiler, units, runner, target, cpu, Path(temp))
            print(f'ok main globals {target}/{cpu}')


if __name__ == '__main__':
    main()
