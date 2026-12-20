/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): the spec is about another function of the same
type (`g.prototype`), not the declaration. -/

namespace Reject.NotTheDecl

def f.prototype (x : UInt64) : UInt64 := x

def g.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "scalar.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ g.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.NotTheDecl
