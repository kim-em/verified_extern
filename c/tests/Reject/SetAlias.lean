/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `set_alias.c` gives the bound
symbol a second name with an assembler `.set`. -/

namespace Reject.SetAlias

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "set_alias.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_set_alias"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SetAlias
