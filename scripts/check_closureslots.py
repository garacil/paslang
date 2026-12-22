#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check both sides of the lifetime proof in gcclosureslots."""
from pathlib import Path
import re
import sys

text = Path(sys.argv[1]).read_text()
call = re.compile(r'^  (?:call|bl) p_f\.0_7_capture$', re.M)
for name, want in (("pas_main", 0), ("p_f.0_10_localtable", 0),
                   ("p_f.0_10_sharedcopy", 2), ("p_f.0_14_throughchannel", 2)):
    body = text.split(name + ":\n", 1)[1].split(".cfi_endproc", 1)[0]
    if len(call.findall(body)) != want:
        sys.exit(f"{name} must call the closure factory {want} times in its assembly")
