/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): the manifest `params.json` defines function-like macros with
several parameters (`VX_ADD(x,y)`, `VX_PICK( a ,b,  c )`). lean-c-frontend's predefined-macro set
writes their parameter lists with `, ` and clang's `-dM` with `,`; the facet's macro check compares
the parameters' spellings, not the white space between them. -/

namespace Accept.MacroParams

def f.prototype (x : UInt64) : UInt64 := x + 2

noncomputable def unit := include_c "macro_params.c" using "params.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_macro_params"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.MacroParams
