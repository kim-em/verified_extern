/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the manifest `undef.json`
undefines `__lean_cfront_has_extension_c_atomic`. lean-c-frontend's predefined-macro set has
`#undef __lean_cfront_has_extension_c_atomic`, but clang's flags include the frontend's features
header, which defines it again. The unit does not use the macro, so the tokens agree; the facet
refuses a clang definition of a name the set undefines, even one of the features header. -/

namespace Reject.ExplicitUndef

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "explicit_undef.c" using "undef.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_explicit_undef"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.ExplicitUndef
