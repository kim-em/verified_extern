/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the manifest `predef.json`
defines `__lean_cfront_elementwise_builtins`, a macro of the frontend's own command line. It is in
lean-c-frontend's predefined-macro set for the manifest (`lean-cfront-embed predefines`), but clang,
started with the frontend's own command line, has it removed again by the frontend's features
header. The unit does not use the macro, so the two preprocessed texts have the same tokens; the
facet refuses clang's predefined macros (`clang -dM`), which are not the frontend's set. -/

namespace Reject.PredefModule

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "predef_module.c" using "predef.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_predefined"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.PredefModule
