/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import Examples.Fnv1a

/-! MUST FAIL the attribute (scripts/c-backend.sh): the unit is declared in another module
(`Examples.Fnv1a`), whose directory the facet would not resolve it against. -/

namespace Reject.CrossModule

def f.prototype (w : UInt64) : UInt64 := Examples.Fnv1a.fnv1a.prototype w

theorem f.spec : LeanFFI.LeanCImplements [Examples.Fnv1a.unit] "vx_reject_cross_module"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.CrossModule
