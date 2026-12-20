/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `pragma_op.c` writes
`#pragma STDC FP_CONTRACT OFF` with the operator `_Pragma`, through a macro. -/

namespace Reject.PragmaOp

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "pragma_op.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_pragma_op"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.PragmaOp
