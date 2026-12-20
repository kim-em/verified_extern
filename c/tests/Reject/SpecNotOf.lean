/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): the spec is a constant, not literally
`LeanFFI.LeanFnSpec.of sig f`; the decoder unfolds nothing to find `f`. -/

namespace Reject.SpecNotOf

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "scalar.c" using "c.json"

def spec : LeanFFI.LeanFnSpec := LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar" spec := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SpecNotOf
