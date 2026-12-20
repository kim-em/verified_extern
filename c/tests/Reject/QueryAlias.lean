/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the manifest `qalias.json`
defines `VX_HAS` as `__has_attribute`, so the unit's `VX_HAS(cold)` is a query no file names, which
lean-c-frontend answers from what it honours (0: it ignores `cold`) and clang from what it
supports (1). The two preprocessors take different branches, and the facet refuses clang's
preprocessed tokens, which are not the frontend's. -/

namespace Reject.QueryAlias

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "query_alias.c" using "qalias.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_query_alias"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.QueryAlias
