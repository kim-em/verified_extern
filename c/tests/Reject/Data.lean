/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `data.c` defines the bound
symbol as a data object (renamed by an assembler label), not a function. -/

namespace Reject.Data

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "data.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_data"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Data
