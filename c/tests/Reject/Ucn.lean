/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `ucn.c` spells an
identifier with a universal character name, which clang writes as the character it names and
lean-c-frontend as written; a unit's identifiers must be ASCII. -/

namespace Reject.Ucn

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "ucn.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_ucn"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Ucn
