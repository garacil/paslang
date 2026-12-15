#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Read the distributed manual with GNU Info and run two of its examples."""
import html
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
book = root / 'doc/paslang.info'
texi = book.with_suffix('.texi').read_text(encoding='utf-8')
markdown = (root / 'docs/MANUAL.md').read_text(encoding='utf-8')


def run(*args):
    return subprocess.run(args, stdout=subprocess.PIPE, check=True, timeout=30).stdout


def navigation():
    # A tag table offset counts bytes, including UTF-8 and the node separator.
    raw = book.read_bytes()
    tags = re.findall(rb'^Node: (.*)\x7f(\d+)$', raw, re.M)
    names = re.findall(r'^@node (.+)$', texi, re.M)
    assert [name.decode() for name, _ in tags] == names
    assert len(set(names)) == len(names)
    nodes = {}
    for key, offset in tags:
        name = key.decode()
        start = int(offset)
        assert raw[start:start + 2] == b'\x1f\n', name
        content = run('info', '-f', book, '-n', name, '-o', '-')
        assert content.startswith(b'File: paslang.info,  Node: ' + key + b','), name
        # The reader omits the non-printing index cookie.
        recorded = raw[start + 2:raw.index(b'\x1f', start + 2)]
        if name == 'Index':
            recorded = recorded.replace(b'\0\x08[index\0\x08]', b'')
        assert content == recorded, name
        nodes[name] = content.decode()
    for name in names[1:]:
        parent = nodes[name].splitlines()[0].split('Up: ')[1]
        assert '\n* ' + name + '::\n' in nodes[parent], name
    links = [' '.join(s.split()) for s in re.findall(r'\*note\s+([^:]+)::', raw.decode(), re.I)]
    assert links == re.findall(r'@ref\{([^}]+)\}', texi)
    assert set(links) <= nodes.keys()
    entries = re.findall(r'^\* (.+):[ \t]+(.+?)\.\s+\(line\s+\d+\)', nodes['Index'], re.M)
    assert len(entries) == len(re.findall(r'^@[cf]index ', texi, re.M))
    assert all(target in nodes for _, target in entries)
    for entry in [('--help', 'Commands'), ('-cpu', 'Commands'),
                  ('TcpListenAt', 'Sockets with pasnet'), ('Integer', 'Types')]:
        assert entry in entries, entry
    for name, words in {
        'Top': ['GNU Free Documentation License', 'garacilb@gmail.com', 'no Invariant Sections'],
        'Installation': ['./configure', 'make installcheck', 'make check-offline'],
        'Types': ['Type - ‘Integer’', '_Size_ - 8', 'PByte(@x)^', 'año nuevo'],
        'Channels': ['pas Producer(5)', 'Recv(c, x)'],
        'Debugging': ['paslangc -debug', 'PASLANG_DEBUG'],
        'Conditional compilation': ['{$TUNE name}'],
    }.items():
        for word in words:
            assert word in ' '.join(nodes[name].split()), (name, word)
    print(f'GNU Info verified {len(nodes)} nodes, {len(links)} references and {len(entries)} entries')
    return nodes


def examples(compiler, units, target, *runner):
    nodes = navigation()
    with tempfile.TemporaryDirectory(dir='build', prefix='manual-test-') as tmp:
        for chapter, name in [('Installation', 'hello'), ('Channels', 'concurrent')]:
            block = next(b for b in re.findall(r'^```pascal\n(.*?)^```$', markdown, re.M | re.S)
                         if f'program {name};' in b)
            lines = nodes[chapter].splitlines()
            start = lines.index('     program ' + name + ';') - block.splitlines().index('program ' + name + ';')
            listing = ''.join(s[5:] + '\n' for s in lines[start:start + len(block.splitlines())])
            assert listing == block, name
            exe = Path(tmp) / name
            source = exe.with_suffix('.paslang')
            source.write_text(listing, encoding='utf-8')
            run(compiler, '-Fu', units, '-target', target, '-cpu', 'base', '-o', exe, source)
            expected = (root / 'examples' / (name + '.out')).read_bytes()
            assert run(*runner, exe) == expected, name
            print('ok GNU Info example', name, target)


def normal(text):
    return ' '.join(text.translate(str.maketrans("’‘“”–", "''\"\"-")).replace('…', '...').split())


def check_tables(page):
    # Compare complete rows including repeated labels. Translate Texinfo's
    # chapter titles back to the original section numbers before comparison.
    numbers = {name: str(n) for n, name in enumerate(re.findall(r'^@node (.*)\n@chapter ', texi, re.M), 1)}
    page = re.sub(r'<a class="ref" href="#([^"]+)">[^<]*</a>',
                  lambda m: '§' + numbers[m[1].replace('-', ' ')], page)
    rows = re.findall(r'^<dt>(.*?)</dd>', page, re.M | re.S)
    powers = str.maketrans('⁻²³⁴⁵⁶', '-23456')
    position = 0
    for table in re.findall(r'^(?:\|[^\n]+\|\n){3,}', markdown, re.M):
        cells = [line[1:-1].replace(r'\|', '\0').split('|') for line in table.splitlines()]
        for row in cells[2:]:
            expected = ' '.join(label + ' - ' + value for label, value in zip(cells[0], row, strict=True))
            expected = expected.replace('\0', '|').replace('`', '').replace('**', '')
            expected = re.sub(r'\[([^\]]+)\]\(([^)]+)\)', r'\1 (\2)', expected)
            expected = re.sub(r'[⁻²³⁴⁵⁶]+', lambda m: '^' + m[0].translate(powers), expected)
            actual = html.unescape(re.sub(r'<[^>]+>', '', rows[position])).replace('¶', '')
            assert normal(actual) == normal(expected), f'HTML differs at table row {position + 1}'
            position += 1
    assert position == len(rows)
    return position


def formats(directory):
    page = (directory / 'paslang.html').read_text(encoding='utf-8')
    ids = set(re.findall(r' id="([^"]+)"', page))
    anchors = set(re.findall(r' href="#([^"]+)"', page))
    assert anchors and not anchors - ids, anchors - ids
    examples_html = re.findall(r'<pre class="example-preformatted">(.*?)</pre>', page, re.S)
    code = [html.unescape(re.sub(r'<[^>]+>', '', s)) for s in examples_html]
    listings = re.findall(r'^```[^\n]*\n(.*?)^```$', markdown, re.M | re.S)
    assert code[:-1] == listings
    # HTML parsers discard one newline immediately after the opening pre tag.
    assert code[-1].removeprefix('\n') == (root / 'COPYING.DOC').read_text(encoding='utf-8').rstrip() + '\n'
    rows = check_tables(page)
    assert page.count('<em class="emph">') == texi.count('@emph{')
    assert page.count('<a class="ref"') == texi.count('@ref{')
    assert '`' not in re.sub(r'@smallexample\n.*?@end smallexample', '', texi, flags=re.S)
    pages = []
    for fmt in ('pdf', 'dvi'):
        job = directory / fmt
        assert (job / 'paslang.texi').read_text(encoding='utf-8') == texi
        assert (job / 'texinfo.tex').read_bytes() == (root / 'doc/texinfo.tex').read_bytes()
        log = (job / 'paslang.log').read_text(encoding='utf-8', errors='replace')
        issue = re.search(r'^!|Overfull |Missing character:|undefined reference', log, re.M | re.I)
        assert not issue, (fmt, issue[0])
        count = re.search(r'Output written on paslang\.' + fmt + r' \((\d+) pages', log)
        assert count and (directory / ('paslang.' + fmt)).stat().st_size, fmt
        pages.append(int(count[1]))
    assert pages[0] == pages[1]
    ps = (directory / 'paslang.ps').read_bytes()
    assert ps.startswith(b'%!PS-Adobe-')
    assert len(re.findall(rb'^%%Page: ', ps, re.M)) == pages[0]
    # The bitmap fallback can display the right glyph but copy it as 'a'.
    pdf = run('pdftotext', '-raw', directory / 'paslang.pdf', '-').decode()
    for sample in ('program hello;', 'program concurrent;', 'paslangc -debug',
                   'FUTURE REVISIONS OF THIS LICENSE', 'ł is l'):
        if sample not in ' '.join(pdf.split()):
            raise ValueError(f'PDF text missing {sample!r}. Check the CM-Super fonts and maps.')
    print(f'ok Texinfo HTML with {rows} table rows, PDF and DVI with {pages[0]} pages each, PostScript page count matches')


if __name__ == '__main__':
    if sys.argv[1] == '--formats':
        navigation()
        formats(Path(sys.argv[2]))
    else:
        examples(*sys.argv[1:])
