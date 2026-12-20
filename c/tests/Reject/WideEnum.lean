/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `wide_enum.c` has an enumerator outside the range of
`int`, which clang takes at the pinned flags and lean-c-frontend's elaboration warns about: a
warning of the frontend's, refused by the units check (an elaboration warning, where
`Reject.WideEnum` and `Reject.SysWarning` are preprocessing ones). -/

namespace Reject.WideEnum

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "wide_enum.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_wide_enum"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.WideEnum
