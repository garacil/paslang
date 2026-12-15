#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check book navigation, GNU Info examples and plain terminal output."""
import html
from html.parser import HTMLParser
import os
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
        'Security': ['garacilb@gmail.com', 'InsecureSkipVerify', 'SessionTickets',
                     'Argon2idHash', 'GetTempFileName', 'RaiseFdLimit'],
        'Debugging': ['paslangc -debug', 'PASLANG_DEBUG', 'mktemp -d', '0700',
                      '--debug-listen', 'abstract socket'],
        'Conditional compilation': ['{$TUNE name}'],
    }.items():
        for word in words:
            assert word in ' '.join(nodes[name].split()), (name, word)
    print(f'GNU Info verified {len(nodes)} nodes, {len(links)} references and {len(entries)} entries')
    return nodes


class Book(HTMLParser):
    """Check the combined book as a reader follows its contents and tables."""

    def __init__(self):
        super().__init__()
        self.ids = {}
        self.links = set()
        self.headings = []
        self.contents = []
        self.in_nav = False
        self.labels = set()
        self.tables = 0
        self.columns = self.cells = 0

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        ident = a.get('id')
        if ident:
            assert ident not in self.ids, f'duplicate book destination {ident}'
            self.ids[ident] = tag, a
        if tag == 'nav':
            self.in_nav = True
        if tag == 'a' and a['href'].startswith('#'):
            target = a['href'][1:]
            self.links.add(target)
            if self.in_nav:
                self.contents.append(target)
        if tag in ('h1', 'h2', 'h3') and not self.in_nav:
            self.headings.append(a['id'])
        if tag == 'label':
            self.labels.add(a['for'])
        if tag == 'table':
            self.tables += 1
            self.columns = 0
        if tag == 'tr':
            self.cells = 0
        if tag == 'th':
            assert a.get('scope') == 'col', self.tables
            self.columns += 1
        if tag == 'td':
            self.cells += 1

    def handle_endtag(self, tag):
        if tag == 'nav':
            self.in_nav = False
        if tag == 'tr':
            assert self.columns and self.cells in (0, self.columns), self.tables


def check_book():
    page = (root / 'docs/manual/index.html').read_text(encoding='utf-8')
    book = Book()
    book.feed(page)
    book.close()
    assert book.links <= book.ids.keys(), book.links - book.ids.keys()
    assert book.contents and book.contents == book.headings
    assert book.ids['sqlite'][0] == 'h1'
    assert book.tables and book.ids['main'][0] == 'main'
    assert book.ids['main'][1]['tabindex'] == '-1'
    assert re.search(r'<body>\s*<a [^>]*href="#main"', page)
    assert 'q' in book.labels and book.ids['status'][1]['role'] == 'status'
    assert book.ids['menu'][1]['aria-controls'] == 'toc'
    assert book.ids['menu'][1]['aria-expanded'] == 'false'
    assert 'hidden' not in book.ids['toc'][1] and book.ids['toc'][0] == 'ul'
    print(f'ok HTML book with {len(book.headings)} destinations and {book.tables} tables')


def check_text(compiler, units, target, runner, work):
    def plain(command, status=0, keys=b''):
        result = subprocess.run(command, input=keys, capture_output=True, timeout=30,
                                env=dict(os.environ, LC_ALL='C', TERM='dumb', NO_COLOR='1'))
        out, err = result.stdout, result.stderr
        assert result.returncode == status and not (out if status else err), result
        text = (err if status else out).decode('utf-8')
        assert text.endswith('\n') and all(c in '\t\n' or ord(c) >= 32 and
                                          not 127 <= ord(c) <= 159 for c in text), text
        return text

    assert '--help' in plain([compiler, '--help'])
    source = work / 'invalid.paslang'
    source.write_text('program invalid;\nfunction F: Integer;\nbegin\n  Result := 1;\n'
                      'end;\nbegin\n  F() := 2;\nend.\n', encoding='utf-8')
    args = [compiler, '-Fu', units, '-target', target, '-cpu', 'base']
    error = plain([*args, '-o', work / 'invalid', source], 1)
    assert 'cannot assign to the result of a call' in error and '7:3' in error and source.name in error, error
    demo = work / 'demo'
    run(*args, '-debug', '-o', demo, work / 'hello.paslang')
    console = plain([*runner, demo, '--debug-mode'], keys=b'help\nwhere\ncontinue\nquit\n')
    for word in ('stopped at main', 'hello.paslang:', '(pasdbg) help', '(pasdbg) where',
                 'continue', 'hello world', 'the program ended'):
        assert word in console, (word, console)
    # Both processes inherit this directory. TemporaryDirectory can
    # return an absolute path too long for the Unix socket address.
    assert work.stat().st_mode & 0o077 == 0
    sock = Path(os.path.relpath(work)) / 'control'
    with subprocess.Popen([*runner, demo, '--debug-listen', sock], stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, env=dict(os.environ, LC_ALL='C')) as server:
        try:
            reply = plain([*runner, demo, '--debug-attach', sock], keys=b'where\ncontinue\n')
            assert 'stopped at main' in reply and 'the program ended' in reply, reply
            assert server.communicate(timeout=30) == (b'hello world\n', b'')
            assert server.returncode == 0
        finally:
            if server.poll() is None:
                server.kill()
                server.wait()
            sock.unlink(missing_ok=True)
    print('ok plain help, located diagnostic and both debugger consoles', target)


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
        check_text(compiler, units, target, runner, Path(tmp))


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
    check_book()
    if sys.argv[1] == '--formats':
        navigation()
        formats(Path(sys.argv[2]))
    else:
        examples(*sys.argv[1:])
