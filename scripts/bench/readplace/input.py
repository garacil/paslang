# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# SPDX-License-Identifier: GPL-3.0-or-later

"""Generate complete 64-request batches on stdout."""
import sys

batches = int(sys.argv[1])
for i in range(64 * batches):
    method = ("GET", "PUT", "DELETE")[i % 3]
    payload = chr(65 + i % 26) * (8 + 17 * i % 71)
    print(f"{method} /items/{i:08x} tag={payload}")
