// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
#include "textflag.h"

TEXT ·pause(SB),NOSPLIT,$0-0
    PAUSE
    RET
