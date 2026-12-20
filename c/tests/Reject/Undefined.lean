/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `undefined.c` does not define
the bound symbol `vx_reject_undefined`. -/

namespace Reject.Undefined

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "undefined.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_undefined"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Undefined
