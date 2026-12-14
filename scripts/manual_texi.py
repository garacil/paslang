#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later. See COPYING. No warranty.
"""Build the English Texinfo, GNU Info and plain text editions of MANUAL.md.

Run with --check to regenerate in a temporary directory and compare the
published files. Both modes use GNU makeinfo. No compiler is required.
"""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile
import textwrap

names = ['Installation', 'Programs and units', 'Types', 'Control flow', 'Routines',
         'Records and slices', 'Classes', 'Generics', 'Exceptions', 'Channels',
         'Maps', 'JSON', 'Synchronization', 'Strings and hashes', 'Real numbers',
         'Core library', 'Time and ordering', 'SysUtils', 'Runtime', 'Differences',
         'Reserved words', 'Commands']
out = []


def line(s=''):
    out.append(s.rstrip())


def escape(s):
    return re.sub(r'[@{}]', lambda m: '@' + m[0], s)


def inline(text):
    def frag(m):
        code, bold, label, uri, section = m.groups()
        if code:
            return '@code{' + escape(code) + '}'
        if bold:
            return '@strong{' + escape(bold.strip('`')) + '}'
        if uri:
            label = escape(label.strip('`'))
            if uri.startswith('https://'):
                url = escape(uri).replace(',', '@comma{}')
                return '@uref{' + url + ', ' + label.replace(',', '@comma{}') + '}'
            return label + ' (@file{' + escape(uri) + '})'
        # Leave subsection numbers and references to other standards alone.
        if (section and 0 < int(section) <= len(names)
                and not re.match(r'\.\d', text[m.end():])
                and not re.search(r'(?:RFC *[0-9]+ +|§)$', text[:m.start()])):
            return '@ref{' + names[int(section) - 1] + '}'
        return escape(m[0])

    pat = r'`([^`]+)`|\*\*([^*]+)\*\*|\[([^\]]+)\]\(([^)]+)\)|§([0-9]+)|[@{}]'
    powers = str.maketrans('⁻²³⁴⁵⁶', '-23456')
    text = re.sub(r'[⁻²³⁴⁵⁶]+', lambda m: '^' + m[0].translate(powers), text)
    return re.sub(pat, frag, text)


def table(group):
    # Use a labelled list for wide tables. Each field keeps its heading
    # when read linearly by Info or a screen reader.
    def split(row):
        cells = re.split(r'(?<!\\)\|', row.strip()[1:-1])
        return [s.strip().replace(r'\|', '|') for s in cells]

    head = split(group[0])
    if len(group) < 2 or not re.fullmatch(r'[-:| ]+', group[1]):
        line('@smallexample')
        for s in group:
            line(escape(s))
        line('@end smallexample')
        return
    line('@table @asis')
    for s in group[2:]:
        data = split(s)
        if len(data) != len(head):
            raise ValueError(f'wrong column count in {s}')
        line('@item ' + inline(head[0]) + ' -- ' + inline(data[0]))
        for field, value in zip(head[1:], data[1:]):
            line('@emph{' + inline(field) + '} -- ' + inline(value))
            line()
    line('@end table')


def render(text):
    lines = text.splitlines()
    pre = False
    i = 0
    while i < len(lines):
        s = lines[i]
        i += 1
        if s.startswith('```'):
            line('@end smallexample' if pre else '@smallexample')
            pre = not pre
        elif pre:
            if len(s) > 79:
                # A line break in a printed listing is not source text.
                line('@iftex')
                for fragment in textwrap.wrap(s, width=78, replace_whitespace=False,
                                              subsequent_indent='  ', break_on_hyphens=False):
                    line(escape(fragment))
                line('@end iftex')
                line('@ifnottex')
                line(escape(s))
                line('@end ifnottex')
            else:
                line(escape(s))
        elif s.startswith('|') and s.endswith('|'):
            start = i - 1
            while i < len(lines) and lines[i].startswith('|') and lines[i].endswith('|'):
                i += 1
            table(lines[start:i])
        elif s.startswith('### '):
            title = s[4:].replace('`', '')
            if title == 'The debugger inside the executable':
                line('@node Debugging')
                line('@section ' + escape(title))
            else:
                line('@subheading ' + escape(title))
            line('@cindex ' + escape(title))
        elif s.startswith('#### '):
            line('@subsubheading ' + inline(s[5:]))
        else:
            line(inline(s))
    if pre:
        raise ValueError("unclosed code block in the manual")


def write(root, filename):
    out.clear()
    md = (root / 'docs/MANUAL.md').read_text(encoding='utf-8')
    md, notice = md.rsplit('\n---\n', 1)
    pieces = re.split(r'^## (\d+)\. (.*)\n', md, flags=re.M)
    if len(pieces) != 1 + 3 * len(names):
        raise ValueError("update the Texinfo node list to match the chapter count")
    line(r'\input texinfo')
    line('@setfilename paslang.info')
    line('@afourpaper')
    line('@paragraphindent none')
    line('@settitle The paslang programmer’s manual')
    line('@documentencoding UTF-8')
    line('@documentlanguage en')
    line('@dircategory Software development')
    line('@direntry')
    line('* paslang: (paslang).           Native Pascal with lightweight routines and channels.')
    line('@end direntry')
    line('@copying')
    line(escape(notice.strip()))
    line('@end copying')
    line('@titlepage')
    line("@title The paslang programmer's manual")
    line('@subtitle Native Pascal on GNU/Linux')
    line('@author Germán Luis Aracil Boned <garacilb@@gmail.com>')
    line('@page')
    line('@insertcopying')
    line('@end titlepage')
    line('@contents')
    line('@ifnottex')
    line('@node Top')
    line("@top The paslang programmer's manual")
    render(pieces[0].split('Contents\n')[0].split('\n', 1)[1])
    line('@insertcopying')
    line('@end ifnottex')
    line('@menu')
    for node in names + ['GNU Free Documentation License', 'Index']:
        line('* ' + node + '::')
    line('@end menu')
    for i, node in enumerate(names):
        num, title, body = pieces[1 + 3*i:4 + 3*i]
        if int(num) != i + 1:
            raise ValueError(f"unexpected chapter number {num} for {node}")
        line('@node ' + node)
        line('@chapter ' + escape(title))
        line('@cindex ' + escape(title))
        if node == 'Installation':
            line('@iftex')
            line('Long code lines wrap in this printed edition. The examples in the '
                 'source archive preserve the original line breaks.')
            line('@end iftex')
        if node == 'Runtime':
            line('@menu')
            line('* Debugging::')
            line('@end menu')
        render(body)
    line('@node GNU Free Documentation License')
    line('@appendix GNU Free Documentation License')
    line('@smallexample')
    line(escape((root / 'COPYING.DOC').read_text(encoding='utf-8').rstrip()))
    line('@end smallexample')
    line('@node Index')
    line('@unnumbered Subject index')
    line('@printindex cp')
    line('@bye')
    filename.write_text('\n'.join(out) + '\n', encoding='utf-8')


def build(root, directory):
    texi = directory / 'paslang.texi'
    write(root, texi)
    for name, options in [('paslang.info', []), ('paslang.txt', ['--plaintext'])]:
        subprocess.run(['makeinfo', '--no-split', *options, '-o', name, texi.name],
                       cwd=directory, check=True)

    # Keep one final newline in the text edition. Info uses byte offsets,
    # so its file must stay exactly as makeinfo wrote it.
    plain = directory / 'paslang.txt'
    text = plain.read_text(encoding='utf-8').rstrip('\n') + '\n'
    plain.write_text(text, encoding='utf-8')

    # Check every fenced listing, including commands and expected output.
    # makeinfo indents the nonempty lines in a small example by five spaces.
    md = (root / 'docs/MANUAL.md').read_text(encoding='utf-8')
    listings = re.findall(r'^```[^\n]*\n(.*?)^```$', md, re.M | re.S)
    position = 0
    for number, block in enumerate(listings, 1):
        lines = ['     ' + line.rstrip() if line.strip() else ''
                 for line in block.rstrip().splitlines()]
        expected = '\n'.join(lines) + '\n'
        start = text.find(expected, position)
        if start < 0:
            raise ValueError(f'listing {number} differs from MANUAL.md')
        position = start + len(expected)
    print(f'{len(names)} chapters and {len(listings)} listings checked')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='fail if any edition is stale')
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    destination = root / 'doc'
    scratch = root / 'build'
    scratch.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='manual-', dir=scratch) as work:
        directory = Path(work)
        build(root, directory)
        if not args.check:
            destination.mkdir(exist_ok=True)
        for suffix in ('texi', 'info', 'txt'):
            generated = directory / ('paslang.' + suffix)
            published = destination / generated.name
            if args.check:
                if not published.is_file() or published.read_bytes() != generated.read_bytes():
                    raise SystemExit(f'{published.name} is missing or stale, regenerate with '
                                     'python3 scripts/manual_texi.py')
            else:
                generated.replace(published)


if __name__ == '__main__':
    main()
