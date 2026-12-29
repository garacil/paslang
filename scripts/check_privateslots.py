#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check both sides of the lifetime proof in gcprivateslots."""
from pathlib import Path
import re
import sys


def check(path, inline):
    text = Path(path).read_text()
    for name in ("dynamic", "fixed", "shared", "retained", "replace", "publish", "partial"):
        label = f"p_f.0_{len(name)}_{name}:\n"
        body = text.split(label, 1)[1].split(".cfi_endproc", 1)[0]
        calls = set(re.findall(r"^  (?:call|bl) (\S+)$", body, re.M))
        private = inline and name in ("dynamic", "fixed")
        heap = any(c == "rt_alloc" or c.startswith("pas_new.") for c in calls)
        if heap == private:
            sys.exit(f"{path} {name} has unexpected allocation calls {calls}")
        barrier = not private and name != "fixed"
        if ("rt_gcstorep" in calls) != barrier:
            sys.exit(f"{path} {name} has unexpected write barriers {calls}")
        if ("rt_setlength" in calls) != (barrier and name != "replace"):
            sys.exit(f"{path} {name} has unexpected table storage {calls}")
        if ("p_f.0_6_choose" in calls) == inline:
            sys.exit(f"{path} {name} has unexpected selection calls {calls}")


check(sys.argv[1], True)
check(sys.argv[2], False)
