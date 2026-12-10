# Copyright (C) 2026 Germán Luis Aracil Boned <garacil@tucall.com>
# SPDX-License-Identifier: GPL-3.0-or-later

"""Generate complete 64-request batches on stdout."""
import argparse
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("batches", type=int)
shapes = parser.add_mutually_exclusive_group()
shapes.add_argument("--long-lines", action="store_true", help="cycle across buffer boundaries")
shapes.add_argument("--oversized", action="store_true", help="one line over 1 MiB per batch")
args = parser.parse_args()
lengths = (4095, 4096, 8191, 8192, 16387, 65539, 17, 197)
for i in range(64 * args.batches):
    if args.long_lines or args.oversized:
        if args.long_lines:
            size = lengths[i % len(lengths)]
        else:
            size = 1048589 if i % 64 == 0 else 31
        sys.stdout.buffer.write(bytes([65 + i % 26]) * size + b"\n")
    else:
        method = ("GET", "PUT", "DELETE")[i % 3]
        payload = chr(65 + i % 26) * (8 + 17 * i % 71)
        print(f"{method} /items/{i:08x} tag={payload}")
