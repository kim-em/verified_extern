/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): the signature is a constant, not a literal
`LeanFFI.LeanSig.mk [args] res`. -/

namespace Reject.SigNotLiteral

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "scalar.c" using "c.json"

def sig : LeanFFI.LeanSig := ⟨[.uint64], .uint64⟩

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of sig f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SigNotLiteral
