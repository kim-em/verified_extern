/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `wrong_type.c` defines
`vx_reject_wrong_type` with 32-bit types, against EmitC's `uint64_t vx_reject_wrong_type(uint64_t)`.
The attribute accepts it: the stand-in statement says nothing about the C. -/

namespace Reject.WrongType

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "wrong_type.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_wrong_type"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.WrongType
