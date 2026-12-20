/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): `decls_apart.c` branches on `LEAN_CLOSURE_MAX_ARGS`, a macro
of `lean.h`, which the frontend never defines for it; the facet's declarations of the bound symbols
are preprocessed apart from the unit, so clang takes the same branch. -/

namespace Accept.DeclsApart

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "decls_apart.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_decls_apart"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.DeclsApart
