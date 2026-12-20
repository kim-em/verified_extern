/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): the unit's value is not the literal that
`include_c` writes, but a structure whose fields are another constant's. -/

namespace Reject.NotLiteral

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def frozen := include_c "scalar.c" using "c.json"

noncomputable def unit : LeanCFrontend.Embed.Included := { frozen with source := frozen.source }

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.NotLiteral
