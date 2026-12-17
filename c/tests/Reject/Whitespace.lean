/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `whitespace.c` defines a global
whose name (an assembler label) contains a space. -/

namespace Reject.Whitespace

def f.prototype (x : UInt64) : UInt64 := x

def unit : CFrontend.FrozenUnit := include_c "whitespace.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_whitespace" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Whitespace
