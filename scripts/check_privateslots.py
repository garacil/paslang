#!/usr/bin/env python3
# Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check both sides of the lifetime proof in gcprivateslots."""
from pathlib import Path
import re
import sys


def check(path, inline):
    text = Path(path).read_text()
    for name in ("dynamic", "fixed", "shared", "retained", "replace", "publish", "partial",
                 "stream", "ordered", "large", "observed"):
        label = f"p_f.0_{len(name)}_{name}:\n"
        body = text.split(label, 1)[1].split(".cfi_endproc", 1)[0]
        sequence = re.findall(r"^  (?:call|bl) (\S+)$", body, re.M)
        calls = set(sequence)
        if name in ("stream", "ordered", "observed"):
            # Stream materializes only the final winner before the
            # fallback. The other two must never enter a fused path.
            if "rt_setlength" not in calls:
                sys.exit(f"{path} {name} lost its heap fallback")
            prefix = sequence[:sequence.index("rt_setlength")]
            allocs = [c for c in prefix if c == "rt_alloc" or c.startswith("pas_new.")]
            if len(allocs) != int(inline and name == "stream") or "rt_gcstorep" in prefix:
                sys.exit(f"{path} {name} has unexpected fast path {prefix}")
            if name == "stream" and sequence.count("rt_gcstorep") != 2:
                sys.exit(f"{path} missing fallback or publication barrier")
        private = inline and name in ("dynamic", "fixed", "large")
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
