/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `expect_hint.c` calls
`__builtin_expect` with the hint `hits++`, which clang evaluates and lean-c-frontend drops. -/

namespace Reject.ExpectHint

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "expect_hint.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_expect_hint"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.ExpectHint
