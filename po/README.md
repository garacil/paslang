# Translating paslang

The compiler, debugger and binding generator share the GNU gettext domain `paslang`.
The English message is the lookup key. The editable Spanish catalog
is [es.po](es.po). The [template](paslang.pot) lists the source file
and line of every use. The tools read UTF-8 MO files directly in
[paslib](../src/lib/paslib.paslang), so installed binaries need neither
libintl nor a system locale database.

## Try a translation

After `make all`, run these commands from the build directory.

~~~sh
export PASLANG_LOCALEDIR="$PWD/build/locale"
LC_ALL=es_ES.UTF-8 LANGUAGE=es bin/paslangc --help flags
LC_ALL=es_MX.UTF-8 LANGUAGE=es bin/pasdbg -h
LC_ALL=es LANGUAGE=es bin/pasbind -h
LC_ALL=C bin/paslangc -h
~~~

After installation, unset `PASLANG_LOCALEDIR` to search relative to the
executable. For `PREFIX/bin/paslangc` the Spanish file is
`PREFIX/share/locale/es/LC_MESSAGES/paslang.mo`. Both tools use
`/proc/self/exe`, so the default tree can move. If you change the
relationship between `bindir` and `localedir`, set `PASLANG_LOCALEDIR` to
the directory containing the language directories. For example, after
`./configure --localedir=/opt/translations`, use
`PASLANG_LOCALEDIR=/opt/translations`. The embedded debug console
resolves the path from the program being debugged.

The first nonempty value of `LC_ALL`, `LC_MESSAGES` and `LANG` selects
the message locale. An absent locale, `C` or `POSIX`, including a codeset
suffix such as `C.UTF-8`, keeps English. Otherwise a nonempty `LANGUAGE`
supplies a colon-separated priority list. For example, `LANGUAGE=fr:es`
requests French first and Spanish for missing translations. A C or
POSIX entry ends the list. The reader drops codeset suffixes. For
`es_MX.UTF-8@formal` it tries `es_MX@formal`, `es@formal`, `es_MX`
and `es`, in that order. Each message falls back to its English key.

## Edit or add a catalog

Use the GNU gettext tools. Update the template in the **source root**.
The extractor reads Pascal string literals, including doubled quotes
and lines joined with `#10 +`. It sorts keys and source references
deterministically and omits machine paths and timestamps.

~~~sh
make pot
msgmerge --update --backup=none po/es.po po/paslang.pot
~~~

For a new language, choose the language name in place of `fr`.

~~~sh
msginit --no-translator -i po/paslang.pot -l fr -o po/fr.po
~~~

Check the header and save the file in UTF-8. Edit `msgstr`, leaving
`msgid` and the source references intact. Review `fuzzy` entries before
removing that flag. Preserve indentation and line breaks in examples.
Keep commands, options, Pascal syntax, API names, addresses, environment
variables and literal output unchanged.

Messages marked `qt-format` use numbered arguments. A translation may
reorder them. Use each of `%1` through `%9` present in the original
exactly once. For example, `%1 in %2` becomes `%1 en %2`. The runtime
inserts each value once, so a file name containing `%2` stays intact.
If a translation loses, duplicates or invents a slot, the formatter
uses the English pattern. The format flag enables GNU `msgfmt` checks.
No Qt library is involved.

~~~sh
make check-po
make all
~~~

`make check-po` verifies the template against the sources, compares the
catalogs to it and compiles them with `msgfmt --check`. Spanish must
cover every entry. Other languages may have empty translations.
An out-of-tree `make pot` writes `build/po/paslang.pot` there and leaves
the source template unchanged. `make install` and `make uninstall`
manage only this domain in each language directory. Commit the PO
sources and template. MO files are build products.

## Message inventory

| Source | Text for translation | Data that stays literal |
|---|---|---|
| `cmd/paslangc`, `src/compiler/pashelp` | Usage, topics, option explanations, license and support text | Version line, target and CPU metadata, topic keys, commands, URLs |
| `paslex`, `pasparse`, `pasiface`, `pasemit`, `pasopt`, `paslib` and the driver | Errors, warnings, hints, diagnostic context and optimization explanations | Source text and positions, identifiers, user directives, file names, token dumps, build inputs, generated code |
| `cmd/pasbind` | Usage, summaries and diagnostics | C identifiers, Clang output and generated Pascal |
| `cmd/pasdbg` and `src/lib/pasdebug` | Usage, console prompts, status and error descriptions | Commands, program output, source listings, protocol requests and replies |

These are the two installed command-line tools. Build scripts, tests,
examples, library return values and fatal messages emitted by the runtime
of a compiled program are outside this domain. A runtime fault can occur
while the allocator or scheduler itself is unavailable. The fault path
does not load catalogs.

For a new tool message use `ToolText('Usage:')` or
`ToolFormat('unknown identifier %1', [Name])`. Keep the first argument
literal and translate whole sentences where possible. Use data to make
decisions before translating. The make checks run in a fixed locale.
[The integration test](../scripts/check_messages.py) selects its own
locales for both architectures and compares diagnostics, exit codes,
streams, build inputs, assembly and object files.

## Reader limits

The [GNU MO format](https://www.gnu.org/software/gettext/manual/html_node/MO-Files.html)
supports more features than these tools need. The reader accepts
revision 0, either byte order, singular UTF-8 strings and an optional
hash table. It validates descriptor bounds, terminators, UTF-8 and key
order, then searches the sorted original strings in place. It skips
missing or malformed catalogs. It does not convert encodings or implement
plural selection. Use distinct messages if the text requires different
wording.

The first lookup loads an immutable list shared across pasroutines.
Set the environment before launching the program. A new process picks
up new catalogs. The reader examines at most 32 locale entries of up to
80 bytes each, with a 4 MiB limit per file and an 8 MiB read budget.
Use a language name beginning with an ASCII letter. Later characters
may be ASCII letters, digits, `_`, `-`, `.` or `@`. Paths are rejected.

---

Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>.

Permission is granted to copy, distribute and/or modify this document
under the terms of the GNU Free Documentation License, Version 1.3 or
any later version published by the Free Software Foundation, with no
Invariant Sections, no Front-Cover Texts, and no Back-Cover Texts. A
copy of the license is included in the file COPYING.DOC.
