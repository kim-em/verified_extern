/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): a binding stated with `LeanCImplementsFrom Inv`, relative to
an invariant that is a constant, as lvcc #799's interim `ConsBelow` is. The guarantee is conditional
on `Inv` holding after the call's environment operations (`StandIn.LeanFFI`). -/

namespace Accept.ImplFromConst

def f.prototype (x : UInt64) : UInt64 := x + 3

noncomputable def unit := include_c "impl_from_const.c" using "c.json"

/-- A stand-in for lvcc #799's `ConsBelow`. -/
def ConsBelow : LeanFFI.StandIn.Mem → Prop := fun _ => True

theorem f.spec : LeanFFI.LeanCImplementsFrom ConsBelow [unit] "vx_accept_impl_from_const"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.ImplFromConst
