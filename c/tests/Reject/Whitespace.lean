/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `whitespace.c` defines a global
whose name (an assembler label) contains a space. -/

namespace Reject.Whitespace

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "whitespace.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_whitespace"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Whitespace
