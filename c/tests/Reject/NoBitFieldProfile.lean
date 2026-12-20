/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the unit's manifest,
`nobf.json`, does not reject `bit-field-type`, so lean-c-frontend would give bit-fields GCC's types
of their widths in `_Generic`, `typeof` and `sizeof`, which clang does not. -/

namespace Reject.NoBitFieldProfile

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "no_bit_field_profile.c" using "nobf.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_no_bit_field_profile"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.NoBitFieldProfile
