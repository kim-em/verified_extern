/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the unit's manifest,
`debug.json`, defines no `NDEBUG`, which the C backend requires for C externs.
-/

namespace Reject.Debug

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "debug.c" using "debug.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_debug"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Debug
