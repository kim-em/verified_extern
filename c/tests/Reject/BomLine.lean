/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `bom_line.c` begins with a UTF-8
byte-order mark, which clang skips, before a `#line` that hides an assembler label. -/

namespace Reject.BomLine

def f.prototype (x : UInt64) : UInt64 := x

def unit := include_c "bom_line.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_bom_line" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.BomLine
