#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Test the public tools, their installed layout and the native gettext reader."""

import gettext
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile

compiler, debugger, build = (Path(arg).resolve() for arg in sys.argv[1:4])
runner = [Path(sys.argv[4]).resolve(), '-cpu', 'cortex-a53'] if len(sys.argv) > 4 else []
target = 'arm64' if runner else 'amd64'
lib = build / 'a64' if runner else build
locale = build / 'locale'
mo = locale / 'es/LC_MESSAGES/paslang.mo'
clean = {k: v for k, v in os.environ.items()
         if k not in ('LANGUAGE', 'LANG', 'LC_MESSAGES', 'LC_ALL', 'PASLANG_LOCALEDIR', 'PASLANG_LIB')}
spanish = dict(LC_ALL='es_ES.UTF-8')
english = dict(LC_ALL='C')


def command(tool, *args, status=0, directory=locale, **variables):
    env = dict(clean, PASLANG_LOCALEDIR=str(directory), **variables)
    p = subprocess.run([*runner, tool, *args], env=env, input=b'', capture_output=True, timeout=60)
    if p.returncode != status or (status and p.stdout):
        raise AssertionError((p.args, p.returncode, p.stdout, p.stderr))
    return p.stdout, p.stderr


def help_text(**env):
    text, err = command(compiler, '-h', **env)
    assert not err
    return text


def precedence():
    en, es = help_text(**english), help_text(**spanish)
    assert b'\nUsage:\n' in en and b'\nUso:\n' in es
    for option in (b'-o', b'-target', b'-Fu', b'-cpu', b'--help', b'-debug', b'garacilb@gmail.com'):
        assert option in en and option in es
    for value in ('C', 'POSIX', 'C.UTF-8', 'C.utf8'):
        assert help_text(LC_ALL=value, LANGUAGE='es', LANG='es') == en
    assert help_text(LANGUAGE='es') == en
    assert help_text(LANG='es_MX.UTF-8@variant') == es
    assert help_text(LC_ALL='', LC_MESSAGES='es', LANG='de') == es
    assert help_text(LC_ALL='de_DE', LC_MESSAGES='es', LANG='es') == en
    assert help_text(LANG='es', LC_MESSAGES='C') == en
    assert help_text(LC_ALL='de', LANGUAGE='xx:es_AR:de') == es
    assert help_text(LC_ALL='es', LANGUAGE='xx:C:es') == en
    assert help_text(LC_ALL='de', LANGUAGE='../es:es/../es') == en
    assert help_text(LC_ALL='es', directory=work / 'absent') == en
    for tool in (compiler, debugger):
        out, err = command(tool, '--version', **spanish)
        assert not err and b'NINGUNA GARANT' in out
        assert out.splitlines()[0] == command(tool, '-v', **english)[0].splitlines()[0]
    assert command(debugger, '--help', **spanish)[0].startswith(b'Uso: pasdbg [--]')
    bad = command(debugger, '--Keep%1', status=2, **spanish)[1]
    assert bad.startswith('pasdbg: opción desconocida --Keep%1\nUso: pasdbg'.encode())
    assert command(compiler, '-o', status=1, **spanish)[1] == b'paslangc: falta el argumento de -o\n'
    bad = command(compiler, '-checkptrs', status=1, **spanish)[1]
    assert bad == 'paslangc: opción desconocida -checkptrs\n'.encode()
    bad = command(compiler, 'a%2.paslang', 'b.paslang', status=1, **spanish)[1]
    assert bad == b'paslangc: se esperaba un solo archivo fuente, se recibieron a%2.paslang y b.paslang\n'
    topic = command(compiler, '--help', 'Unexpected%2', status=1, **spanish)[1]
    assert b'tema de ayuda desconocido' in topic and b'Unexpected%2' in topic and b'--help index' in topic
    for section in ('flags', 'types', 'lang', 'runtime', 'lib', 'limits', 'examples'):
        output, err = command(compiler, '--help', section, **spanish)
        assert output.startswith(b'## ' + section.encode() + b'\n') and not err
    return en, es


def diagnostics():
    # Keep one physical source and the same executable for the two locales.
    source = work / 'Mixed Case %2.paslang'
    source.write_text('program demo;\nconst Limit = 3;\nbegin\n  Limit := 1;\nend.\n')
    for env, message in [(english, 'cannot assign to a constant at 4:3 in'),
                         (spanish, 'no se puede asignar a una constante en 4:3 en')]:
        _, err = command(compiler, '-Fu', lib, source, status=1, **env)
        assert err == f'paslangc: {message} {source}\n'.encode(), err
    assert command(compiler, '--lex', source, **english) == command(compiler, '--lex', source, **spanish)
    source.write_text('program demo;\n{$warning Keep_AbC %2}\nbegin\n  WriteLn(Keep_Mixed);\nend.\n')
    _, err = command(compiler, '-Fu', lib, source, status=1, **spanish)
    assert err == (f'paslangc: advertencia: Keep_AbC %2 en 2 en {source}\n'
                   f'paslangc: identificador desconocido Keep_Mixed en 4:11 en {source}\n').encode(), err
    outputs = []
    for env in (english, spanish):
        obj = work / 'test'
        data, err = command(compiler, '-Fu', lib, '-c', '-cpu', 'base', '-build-inputs',
                            '-warn-case-shadow', '-o', obj, 'testdata/casedup/shadow.paslang', **env)
        assert b'coUNTER' in err and b'Counter' in err and b'19:19' in err
        assert (b'warning:' if env is english else b'advertencia:') in err
        assert data and b'testdata/casedup/shadow.paslang' in data
        outputs.append((data, obj.with_suffix('.s').read_bytes(), obj.with_suffix('.o').read_bytes()))
    assert outputs[0] == outputs[1], 'translation affected generated code or build inputs'

    # Rendering a rejection reason must never change an inlining decision.
    objects = []
    for env in (english, spanish):
        obj = work / 'selectjoin'
        _, err = command(compiler, '-Fu', lib, '-c', '-cpu', 'base', '-inline-trace',
                         '-o', obj, 'testdata/selectjoin.paslang', **env)
        reason = ('Pick stays a call: parameter a is not a scalar' if env is english else
                  'Pick conserva la llamada porque el parámetro a no es escalar')
        assert reason.encode() in err, err
        objects.append((obj.with_suffix('.s').read_bytes(), obj.with_suffix('.o').read_bytes()))
    assert objects[0] == objects[1], 'translation affected select or inlining'


def custom(name, translations, endian='little'):
    domain = work / name / 'LC_MESSAGES' / 'paslang.mo'
    domain.parent.mkdir(parents=True, exist_ok=True)
    po = r'msgid ""' + '\n' + r'msgstr "Content-Type: text/plain; charset=UTF-8\n"' + '\n'
    for key, value in translations.items():
        po += f'\nmsgid {json.dumps(key)}\nmsgstr {json.dumps(value)}\n'
    subprocess.run(['msgfmt', '--no-hash', '--endianness=' + endian, '-o', domain, '-'],
                   input=po.encode(), check=True)
    return domain


def catalogs(en, es):
    # Compare against a reader independent of the compiler.
    with mo.open('rb') as stream:
        oracle = gettext.GNUTranslations(stream)
    assert oracle.gettext('Usage:') == 'Uso:'
    assert oracle.gettext('unlisted') == 'unlisted'
    # All Spanish messages must keep each numbered slot, directive and switch.
    template = Path(__file__).resolve().parents[1] / 'po/paslang.pot'
    protected = re.compile(r'%[0-9]+|\b(?:PASLANG_|CPU_)\w+|(?<![A-Za-z0-9])--?[A-Za-z][A-Za-z0-9-]*\b|\{\$\w+')
    for line in template.read_text(encoding='utf-8').splitlines():
        if line.startswith('msgid ') and line != 'msgid ""':
            key = json.loads(line[6:])
            translated = oracle.gettext(key)
            assert sorted(protected.findall(key)) == sorted(protected.findall(translated)), key
    for order in ('little', 'big'):
        custom('es', {'Usage:': 'BASE', 'Help:': 'HELP'}, order)
        custom('es_MX', {'Usage:': 'MX'}, order)
        custom('es_MX@formal', {'Usage:': 'FORMAL'}, order)
        for loc, word in [('es', b'BASE'), ('es_MX.UTF-8', b'MX'), ('es_MX.UTF-8@formal', b'FORMAL')]:
            assert help_text(directory=work, LC_ALL=loc) == en.replace(b'Usage:', word).replace(b'Help:', b'HELP')
        custom('xx', {'Usage:': 'FIRST'}, order)
        assert help_text(directory=work, LC_ALL='es', LANGUAGE='xx:es') == en.replace(
            b'Usage:', b'FIRST').replace(b'Help:', b'HELP')
    src = work / 'Arg%1.paslang'
    src.write_text('program demo;\nconst Limit = 3;\nbegin\n  Limit := 1;\nend.\n')
    error = 'cannot assign to a constant at 4:3'
    for fmt in ('%2 before %1', '%1', '%2 %2', '%1 %2 %3', '%10 %2', '%0 %2'):
        custom('xx', {'%1 in %2': fmt})
        _, got = command(compiler, '-Fu', lib, src, status=1, LC_ALL='xx', directory=work)
        expected = f'{src} before {error}' if fmt == '%2 before %1' else f'{error} in {src}'
        assert got == f'paslangc: {expected}\n'.encode(), got
    path = custom('xx', {'Usage:': 'X', 'Help:': 'Y'})
    data = path.read_bytes()
    count, ids, strings = struct.unpack_from('<III', data, 8)
    n, off = struct.unpack_from('<II', data, strings + (count - 1) * 8)
    cases = [b'', b'junk', data[:27], data[:-1], data + bytes(4194304),
             data[:off] + b'\xff' + data[off+1:], data[:off+n] + b'!' + data[off+n+1:],
             data[:ids+8] + data[ids+16:ids+24] + data[ids+8:ids+16] + data[ids+24:]]
    for index in (0, 4, 8, 12, 16, 20, ids, ids+4, strings+8, strings+12):
        cases.append(data[:index] + b'\xff'*4 + data[index+4:])
    for damaged in cases:
        path.write_bytes(damaged)
        assert help_text(directory=work, LC_ALL='xx') == en
        assert help_text(directory=work, LC_ALL='xx', LANGUAGE='xx:es') == en.replace(
            b'Usage:', b'BASE').replace(b'Help:', b'HELP')
    path.unlink()
    os.mkfifo(path)
    assert help_text(directory=work, LC_ALL='xx') == en
    assert help_text(**spanish) == es


def concurrent():
    client = work / 'toolmessages'
    command(compiler, '-cpu', 'base', '-Fu', lib, '-o', client, 'testdata/toolmessages.paslang', **english)
    for workers in ('1', '4'):
        result = command(client, PASLANG_MAXPROCS=workers, PASLANG_GCSTRESS='1',
                         PASLANG_GCVERIFY='1', PASLANG_GCPOISON='1', **spanish)
        assert result == (b'ok\n', b''), result


with tempfile.TemporaryDirectory(prefix='messages-', dir=build) as temp:
    work = Path(temp)
    catalogs(*precedence())
    diagnostics()
    concurrent()
print('ok gettext', target, 'locales, substitutions, malformed catalogs, diagnostics, code and concurrent readers')
