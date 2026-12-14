#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# GPL version 3 or later. See COPYING. No warranty.
"""Build the English Texinfo, GNU Info and plain text editions of MANUAL.md.

Use --check to regenerate with GNU makeinfo and compare the published files.
Use --verify to check the source and published examples without makeinfo.
"""
import argparse
import os
from pathlib import Path
import re
import shlex
import subprocess
import tempfile
import textwrap

names = ['Installation', 'Programs and units', 'Types', 'Control flow', 'Routines',
         'Records and slices', 'Classes', 'Generics', 'Exceptions', 'Channels',
         'Maps', 'JSON', 'Synchronization', 'Strings and hashes', 'Real numbers',
         'Core library', 'Time and ordering', 'SysUtils', 'Runtime', 'Differences',
         'Reserved words', 'Commands']
# Keep published targets stable. Use the heading for short, simple names.
short_names = {
    'The debugger inside the executable': 'Debugging',
    'The console': 'Debugger console',
    'Operators, bits and compound assignment': 'Operators',
    'Carry, rotations and shifts': 'Rotations',
    'Views: x as T': 'Views',
    'Vectors: V128 and V256': 'Vectors',
    "The machine's words": 'Machine words',
    'TObject, the root of every class': 'TObject',
    'Class methods, class references and class variables': 'Class methods',
    'A timeout, and two arms ready at once': 'Channel timeouts',
    'Trees: the ordered map and set': 'Trees',
    'Records, classes and any value: JsonEncode': 'JsonEncode',
    'Reading records, classes and any value: JsonDecode': 'JsonDecode',
    'Waiting for network I/O': 'Network waits',
    'Streams and HTTP/2': 'HTTP2 streams',
}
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
            return '@strong{' + inline(bold) + '}'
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
    rendered = re.sub(pat, frag, text)
    if '`' in rendered:
        raise ValueError(f'unmatched code span in {text!r}')
    return rendered


def index_terms(field, cell, seen):
    # Index the names in signatures, leaving argument lists out of the index.
    if field not in ('API', 'Type', 'Word', 'Words', 'Unit', 'Routine', 'Option', 'Command'):
        return
    terms = re.findall(r'`(--?[\w-]+|[A-Za-z][\w.]*)(?=[( `])', cell)
    for term in terms:
        if term not in seen and term not in ('a', 'an', 'the', 'x', 'j', 'i'):
            line('@findex ' + term)
            seen.add(term)


def table(group):
    # Use a labelled list for wide tables. Each field keeps its heading
    # when read linearly by Info or a screen reader.
    def split(row):
        cells = re.split(r'(?<!\\)\|', row.strip()[1:-1])
        return [s.strip().replace(r'\|', '|') for s in cells]

    head = split(group[0])
    if len(group) < 2 or not re.fullmatch(r'[-:| ]+', group[1]):
        raise ValueError(f'invalid Markdown table starting with {group[0]}')
    seen = set()
    line('@table @asis')
    for s in group[2:]:
        data = split(s)
        if len(data) != len(head):
            raise ValueError(f'wrong column count in {s}')
        index_terms(head[0], data[0], seen)
        if head[:2] == ['Unit', 'Routine']:
            index_terms(head[1], data[1], seen)
        line('@item ' + inline(head[0]) + ' -- ' + inline(data[0]))
        for field, value in zip(head[1:], data[1:]):
            line('@emph{' + inline(field) + '} -- ' + inline(value))
            line()
    line('@end table')


def section_name(title):
    return short_names.get(title, title)


def menu(nodes):
    if nodes:
        line('@menu')
        for node in nodes:
            line('* ' + node + '::')
        line('@end menu')


def render(text):
    # Markdown permits a soft line break inside code spans and emphasis.
    # Join only prose. Preserve every line and space in fenced examples.
    def prose(s):
        nonlocal i
        while i < len(lines) and lines[i] and not lines[i].startswith(('```', '|', '#', '- ')):
            s += '\n' + lines[i]
            i += 1
        s = re.sub(r'`[^`]+`|\*\*[^*]+\*\*', lambda m: re.sub(r'\n *', ' ', m[0]), s)
        return inline(s)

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
            # makeinfo discards ordinary trailing spaces. Quote them even
            # in examples so the documented output can be used verbatim.
            exact = escape(s.rstrip(' ')) + '@verb{| |}' * (len(s) - len(s.rstrip(' ')))
            if len(s) > 79:
                # A line break in a printed listing is not source text.
                line('@iftex')
                for fragment in textwrap.wrap(s, width=78, replace_whitespace=False,
                                              subsequent_indent='  ', break_on_hyphens=False):
                    line(escape(fragment))
                line('@end iftex')
                line('@ifnottex')
                line(exact)
                line('@end ifnottex')
            else:
                line(exact)
        elif s.startswith('|') and s.endswith('|'):
            start = i - 1
            while i < len(lines) and lines[i].startswith('|') and lines[i].endswith('|'):
                i += 1
            table(lines[start:i])
        elif s.startswith('### '):
            title = s[4:].replace('`', '')
            line('@node ' + section_name(title))
            line('@section ' + escape(title))
            line('@cindex ' + escape(title.replace(': ', ', ')))
        elif s.startswith('#### '):
            line('@subsubheading ' + inline(s[5:]))
        elif s.startswith('- '):
            line('@itemize @bullet')
            while True:
                line('@item')
                line(prose(s[2:]))
                if i == len(lines) or not lines[i].startswith('- '):
                    break
                s = lines[i]
                i += 1
            line('@end itemize')
        else:
            line(prose(s) if s else '')
    if pre:
        raise ValueError("unclosed code block in the manual")


def write(md, license_text, filename):
    out.clear()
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
    line('@syncodeindex fn cp')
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
    introduction = pieces[0].split('Contents\n')[0].split('\n', 1)[1]
    render(introduction)
    line('@insertcopying')
    line('@end ifnottex')
    menu(names + ['GNU Free Documentation License', 'Index'])
    for i, node in enumerate(names):
        num, title, body = pieces[1 + 3*i:4 + 3*i]
        if int(num) != i + 1:
            raise ValueError(f"unexpected chapter number {num} for {node}")
        line('@node ' + node)
        line('@chapter ' + escape(title))
        line('@cindex ' + escape(title.replace(': ', ', ')))
        if node == 'Installation':
            line('@iftex')
            render(introduction)
            line('Long code lines wrap in this printed edition. The examples in the '
                 'source archive preserve the original line breaks.')
            line('@end iftex')
        headings = re.findall(r'^### (.+)$', body, re.M)
        menu([section_name(h.replace('`', '')) for h in headings])
        render(body)
    line('@node GNU Free Documentation License')
    line('@appendix GNU Free Documentation License')
    line('@smallexample')
    line(escape(license_text.rstrip()))
    line('@end smallexample')
    line('@node Index')
    line('@unnumbered Subject index')
    line('@printindex cp')
    line('@bye')
    filename.write_text('\n'.join(out) + '\n', encoding='utf-8')


def build(directory):
    texi = directory / 'paslang.texi'
    makeinfo = shlex.split(os.environ.get('MAKEINFO', 'makeinfo'))
    for name, options in [('paslang.info', []), ('paslang.txt', ['--plaintext'])]:
        result = subprocess.run([*makeinfo, '--no-split', *options, '-o', name, texi.name],
                                cwd=directory, stderr=subprocess.PIPE)
        if result.returncode or result.stderr:
            raise SystemExit(f'{name}: makeinfo exited {result.returncode}\n'
                             + result.stderr.decode(errors='replace'))

    # Keep one final newline in the text edition. Info uses byte offsets,
    # so its file must stay exactly as makeinfo wrote it.
    plain = directory / 'paslang.txt'
    text = plain.read_text(encoding='utf-8').rstrip('\n') + '\n'
    plain.write_text(text, encoding='utf-8')


def verify(md, license_text, directory):
    # Check every fenced listing, including commands and expected output.
    # makeinfo indents nonempty lines in a small example by five spaces.
    listings = re.findall(r'^```[^\n]*\n(.*?)^```$', md, re.M | re.S)
    for name in ('paslang.info', 'paslang.txt'):
        check_listings(directory / name, listings + [license_text.rstrip() + '\n'])
    print(f'{len(names)} chapters and {len(listings)} listings checked in Info and text')


def check_listings(path, listings):
    text = path.read_text(encoding='utf-8')
    position = 0
    for number, block in enumerate(listings, 1):
        lines = ['     ' + line if line else '' for line in block.splitlines()]
        expected = '\n'.join(lines) + '\n'
        start = text.find(expected, position)
        if start < 0:
            raise ValueError(f'{path.name}: listing {number} or license differs from the original')
        position = start + len(expected)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--check', action='store_true', help='regenerate and compare all editions')
    mode.add_argument('--verify', action='store_true', help='check Texinfo and published listings')
    here = Path(__file__).resolve().parent
    # Binary archives put the script, Markdown, license and editions together.
    packaged = (here / 'MANUAL.md').is_file()
    root = here if packaged else here.parent
    parser.add_argument('--manual', type=Path,
                        default=(here if packaged else root / 'docs') / 'MANUAL.md')
    parser.add_argument('--output-dir', type=Path, default=here if packaged else root / 'doc')
    args = parser.parse_args()
    md = args.manual.read_text(encoding='utf-8')
    license_text = (root / 'COPYING.DOC').read_text(encoding='utf-8')
    destination = args.output_dir
    compare = args.check or args.verify
    scratch = Path('build') if compare else destination
    scratch.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='manual-', dir=scratch) as work:
        directory = Path(work)
        write(md, license_text, directory / 'paslang.texi')
        if not args.verify:
            build(directory)
        verify(md, license_text, destination if args.verify else directory)
        for suffix in (('texi',) if args.verify else ('texi', 'info', 'txt')):
            generated = directory / ('paslang.' + suffix)
            published = destination / generated.name
            if compare:
                if not published.is_file() or published.read_bytes() != generated.read_bytes():
                    raise SystemExit(f'{published.name} is missing or stale, regenerate with '
                                     'python3 scripts/manual_texi.py')
            else:
                generated.replace(published)


if __name__ == '__main__':
    main()
