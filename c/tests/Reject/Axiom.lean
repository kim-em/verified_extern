/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): the spec depends on an axiom other than the
standard three. -/

namespace Reject.Axiom

def double.prototype (x : UInt64) : UInt64 := 2 * x

-- A file unit: `lean-cfront-embed update-inline` writes no record for a file that fails to elaborate.
noncomputable def unit := include_c "axiom.c" using "c.json"

axiom trustMe : LeanFFI.LeanCImplements [unit] "vx_reject_axiom"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ double.prototype)

theorem double.spec : LeanFFI.LeanCImplements [unit] "vx_reject_axiom"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ double.prototype) := trustMe

@[verified_extern double.spec] def double := double.prototype

end Reject.Axiom
