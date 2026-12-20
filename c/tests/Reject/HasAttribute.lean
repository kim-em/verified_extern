/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `has_attribute.c` asks
`__has_attribute`, which clang answers itself, and which nothing makes it answer as lean-c-frontend
does. -/

namespace Reject.HasAttribute

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "has_attribute.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_has_attribute"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.HasAttribute
