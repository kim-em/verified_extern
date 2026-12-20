/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the manifest `alias.json` has
the roots `src` and `inc` at one directory, so clang, which names a file by the first prefix map
of its path, could give a header found through `inc` the name `src/…` in `__FILE__`. -/

namespace Reject.AliasRoot

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "alias_root.c" using "alias.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_alias_root"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.AliasRoot
