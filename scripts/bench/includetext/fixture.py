# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Write a synthetic, exactly 125 KiB text resource."""
from pathlib import Path

payload = b''.join(f'{i:05d}  row data  '.encode().ljust(99, b'.') + b'\n' for i in range(1280))
assert len(payload) == 128000
Path('payload.txt').write_bytes(payload)
