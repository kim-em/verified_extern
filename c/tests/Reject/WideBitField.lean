/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `wide_bit_field.c` adds 1 to
an `unsigned long` bit-field of width 40, which lean-c-frontend computes at 40 bits (GCC's type of the
field) and clang at 64. -/

namespace Reject.WideBitField

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "wide_bit_field.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_wide_bit_field"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.WideBitField
