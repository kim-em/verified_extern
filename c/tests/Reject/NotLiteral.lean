/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the attribute (scripts/c-backend.sh): the unit's value is not the literal that
`include_c` writes, since its source is another constant. -/

namespace Reject.NotLiteral

def f.prototype (x : UInt64) : UInt64 := x

def source : String := include_str "scalar.c"

def unit : CFrontend.FrozenUnit := ⟨"scalar.c", source, false⟩

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.NotLiteral
