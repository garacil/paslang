#!/usr/bin/env python3
# This file is part of paslang.
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# paslang is free software under the GNU General Public License,
# version 3 or (at your option) any later version; see the file COPYING.
"""What a program does not reach leaves it (P417, P420), and SQLite is
the library unit sqlite (P418). hello does not name sqlite and carries
nothing of it. sqlnone names it and reaches none of it: a unit's
read-only items, its variables and its typed constants are each a
section of their own, with their roots for the collector linked to
them, so it carries no class table of it (vmt_, rtti_), none of its
methods, routines or variables, only the unit's start (u_sqlite_).
sqluses, which opens a database, carries TSqlite's (a library unit's
names carry the unit's: vmt_t_u.6_sqlite7_tsqlite) and the engine under it,
sqlite3_open_v2 and the tables of SQL's parser (P405: a connection runs
SQL). It prints hello's loaded
bytes (all its sections but the debug ones) and its .data, and refuses
more than BUDGET loaded when one is given.

usage: check_gcsections.py HELLO SQLNONE SQLUSES [BUDGET] [--arm]
"""

import subprocess
import sys


def syms(path, arm):
    nm = 'aarch64-linux-gnu-nm' if arm else 'nm'
    out = subprocess.run([nm, path], capture_output=True, text=True, check=True).stdout
    return {line.split()[-1] for line in out.splitlines() if line.strip()}


def sections(path, arm):
    size = 'aarch64-linux-gnu-size' if arm else 'size'
    out = subprocess.run([size, '-A', path], capture_output=True, text=True, check=True).stdout
    secs = {}
    for line in out.splitlines():
        f = line.split()
        if len(f) == 3 and f[1].isdigit():
            secs[f[0]] = secs.get(f[0], 0) + int(f[1])
    return secs


def loaded(secs):
    return sum(n for name, n in secs.items() if name.startswith(('.text', '.rodata', '.data', 'pas', '.eh_frame')))


def sqlite_syms(names):
    return sorted(s for s in names if 'sqlite' in s.lower() or 'tsql' in s.lower())


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    arm = '--arm' in sys.argv[1:]
    hello, none, uses = args[0], args[1], args[2]
    budget = int(args[3]) if len(args) > 3 else 0
    names = syms(hello, arm)
    readers = names & {'rt_readln', 'p_f.11_pasroutines9_pasreadln',
                       'p_f.11_pasroutines9_readinput', 'p_f.11_pasroutines9_inputtext'}
    if readers:
        raise SystemExit('check_gcsections: hello links unused line input ' + ' '.join(sorted(readers)))
    bad = sqlite_syms(names)
    if bad:
        raise SystemExit('check_gcsections: hello carries %d of sqlite: %s' % (len(bad), ' '.join(bad[:8])))
    unit = sqlite_syms(syms(none, arm))
    bad = [s for s in unit if not s.startswith('u_sqlite_')]
    if bad:
        raise SystemExit('check_gcsections: sqlnone carries %d of sqlite: %s' % (len(bad), ' '.join(bad[:8])))
    if not unit:
        raise SystemExit('check_gcsections: sqlnone carries not even the start of sqlite')
    u = syms(uses, arm)
    for s in ('vmt_t_u.6_sqlite7_tsqlite', 'p_m.21_t_u.6_sqlite7_tsqlite4_open', 'vmt_t_u.6_sqlite12_esqliteerror'):
        if not any(x.startswith(s) for x in u):
            raise SystemExit('check_gcsections: sqluses carries no %s' % s)
    if not any(x.startswith('p_f.6_sqlite15_sqlite3_open_v2') for x in u):
        raise SystemExit('check_gcsections: sqluses carries no sqlite3_open_v2')
    secs = sections(hello, arm)
    n = loaded(secs)
    if budget and n > budget:
        raise SystemExit('check_gcsections: hello loads %d bytes, budget %d' % (n, budget))
    print('check_gcsections: hello carries nothing of sqlite, loads %d bytes, .data %d; sqlnone only its start,'
          ' %d names; sqluses carries TSqlite and the engine' % (n, secs.get('.data', 0), len(unit)))


if __name__ == '__main__':
    main()
