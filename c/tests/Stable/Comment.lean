/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! The identical-bytes regression (scripts/c-backend.sh): a clang unit whose comment the script
edits, so that the object bytes stay the same and the recorded source hash does not: each build
keeps its own record, published under its own key, and the first is left as it was. -/

namespace Stable.Comment

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "comment.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_stable_comment"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Stable.Comment
