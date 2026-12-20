/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): the spec's signature, `UInt64 → UInt64`,
disagrees with the declaration's type, `UInt32 → UInt32` (checked before whether the spec is about
the declaration). -/

namespace Reject.SigMismatch

def f.prototype (x : UInt32) : UInt32 := x

noncomputable def unit := include_c "scalar.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ fun x => x) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SigMismatch
