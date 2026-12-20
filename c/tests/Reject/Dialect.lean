/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the unit's manifest, `c17.json`,
gives the dialect `c17`, which the frontend elaborates, but the C backend compiles `gnu17` only. -/

namespace Reject.Dialect

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "dialect.c" using "c17.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_dialect"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Dialect
