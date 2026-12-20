/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD, then MUST FAIL the `verified_extern.o` facet once changed in a disposable copy of
the checkout (scripts/c-backend.sh, `CRejectRecords`): a symbolic link for a manifest: the script
replaces `symlink.json` by a link to a copy. -/

namespace Drift.Symlink

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "symlink.c" using "symlink.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_drift_symlink"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Drift.Symlink
