#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Exchange a hot rollback journal and a live backup with C SQLite."""
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
import tempfile


def fixture(path):
    with sqlite3.connect(path) as db:
        db.execute("PRAGMA journal_mode=DELETE")
        db.execute("CREATE TABLE fixture(id INTEGER PRIMARY KEY, marker INTEGER, payload BLOB)")
        db.executemany("INSERT INTO fixture VALUES (?,0,zeroblob(700))",
                       ((i,) for i in range(1, 4097)))
    db.close()


def check(command):
    with tempfile.TemporaryDirectory(prefix="rollback-") as directory:
        path = Path(directory) / "0.db"
        backup = path.with_name("copy.db")
        fixture(path)
        # Exit while dirty pages have already spilled. A normal close would
        # roll them back and remove the very journal being tested.
        subprocess.run([sys.executable, "-I", "-c", """
import os, sqlite3, sys
db = sqlite3.connect(sys.argv[1])
db.executescript('PRAGMA locking_mode=EXCLUSIVE; PRAGMA journal_mode=DELETE;'
                 'PRAGMA cache_size=8; BEGIN IMMEDIATE; UPDATE fixture SET id=-id;')
os._exit(0)
""", str(path)], check=True)
        journal = Path(str(path) + "-journal")
        with journal.open("rb") as f:
            assert f.read(8) == bytes.fromhex("d9d505f920a163d7")
        with subprocess.Popen([*command, str(path), str(backup)], stdin=subprocess.PIPE,
                              stdout=subprocess.PIPE, text=True) as server:
            try:
                line = server.stdout.readline().strip()
                assert line == "locked", (line, server.poll())
                assert not Path(str(path) + "-wal").exists()
                blocker = sqlite3.connect(path, timeout=0)
                try:
                    blocker.execute("SELECT id FROM fixture LIMIT 1")
                except sqlite3.OperationalError as e:
                    assert e.sqlite_errorcode == sqlite3.SQLITE_BUSY, e
                else:
                    raise AssertionError("EXCLUSIVE lock did not exclude C reader")
                finally:
                    blocker.close()
                if shutil.which("sqlite3"):
                    busy = subprocess.run(["sqlite3", "-batch", "-init", "/dev/null", str(path),
                                           "SELECT id FROM fixture LIMIT 1"], capture_output=True)
                    assert busy.returncode and b"locked" in busy.stderr, busy
                assert server.communicate("release\n", timeout=15)[0] == "ok\n"
                assert server.returncode == 0
            finally:
                if server.poll() is None:
                    server.kill()
        for file in (path, backup):
            db = sqlite3.connect(file, timeout=0)
            try:
                assert db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
                assert db.execute("PRAGMA journal_mode").fetchone() == ("delete",)
                assert db.execute("SELECT sum(id), sum(marker) FROM fixture").fetchone() == (8390656, 1)
            finally:
                db.close()
        print("ok rollback recovery, contention, release and live backup", sqlite3.sqlite_version)


if __name__ == "__main__":
    check(sys.argv[1:])
