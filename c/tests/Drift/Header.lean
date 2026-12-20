/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD, then MUST FAIL the `verified_extern.o` facet once changed in a disposable copy of
the checkout (scripts/c-backend.sh, `CRejectRecords`): the script patches the copy's checkout of
lean-c-frontend so that `lean-cfront-embed headers` writes `stddef.h`, which `header.c` includes,
with other bytes than the record's. The facet refuses the patched checkout itself (its files are
not the pinned commit's), before it would compare the header digests with the record's. -/

namespace Drift.Header

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "header.c" using "header.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_drift_header"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Drift.Header
