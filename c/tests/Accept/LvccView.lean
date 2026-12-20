/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): an `lvcc` unit whose preprocessing depends on what clang and
lean-cc would decide differently: `__has_include(<stdio.h>)` (false for clang with the toolchain's
freestanding headers, true for lean-cc's own preprocessing on a host with libc headers),
and `__PIE__` (undefined for clang at `-fPIC`), on which clang and lean-c-frontend, which
elaborated the unit in its manifest's pinned environment, agree. lean-cc compiles clang's snapshot,
so it compiles clang's branch, the one the gate and the scans checked; the other branch would not
build. -/

namespace Accept.LvccView

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "lvcc_view.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_lvcc_view"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end Accept.LvccView
