/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `line_marker.c` uses `#line`
to attribute its assembler label to `<built-in>`, which the source scan skips. -/

namespace Reject.LineMarker

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "line_marker.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_line_marker"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.LineMarker
