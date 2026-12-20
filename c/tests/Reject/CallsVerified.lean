/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `calls_verified.c` calls another
verified symbol, `vx_fnv1a_word`, under a declaration of its own. -/

namespace Reject.CallsVerified

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "calls_verified.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_calls_verified"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.CallsVerified
