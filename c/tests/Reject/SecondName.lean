/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `second_name.c` makes the
bound symbol a second name of a static function, by an attribute. -/

namespace Reject.SecondName

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "second_name.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_second_name"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SecondName
