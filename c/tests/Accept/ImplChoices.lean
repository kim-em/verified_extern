/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): `impl_choices.c` asserts the implementation-defined choices
where lean-c-frontend's GCC-like profile and clang could differ (plain `char`'s signedness, the
types of enumerations, the layout of structures, packed, aligned and with bit-fields, `long
double`, integer conversions and shifts, and an `unsigned long` bit-field of width 64, whose
value the bound function computes with); the frontend checks each assertion when it elaborates
the unit, and clang when the facet compiles it, so both agree on each. -/

namespace Accept.ImplChoices

def f.prototype (x : UInt64) : UInt64 := x ^^^ 1

noncomputable def unit := include_c "impl_choices.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_impl_choices"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.ImplChoices
