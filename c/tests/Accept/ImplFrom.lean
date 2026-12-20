/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): a binding stated with `LeanCImplementsFrom Inv`, relative to
an invariant that is an application, as lvcc #799's interim `ConsBelowFn L` of the link `L` is (the
backend registration `VerifiedExternC.cFrom`). The guarantee is conditional on `Inv` holding
after the call's environment operations (`StandIn.LeanFFI`); the decoder does not constrain `Inv`
beyond its type. -/

namespace Accept.ImplFrom

def f.prototype (x : UInt64) : UInt64 := x ^^^ 1

noncomputable def unit := include_c "impl_from.c" using "c.json"

/-- A stand-in for lvcc #799's `ConsBelowFn`: an invariant of a link. -/
def ConsBelowFn (_L : List LeanCFrontend.Embed.Included) : LeanFFI.StandIn.Mem → Prop := fun _ => True

theorem f.spec : LeanFFI.LeanCImplementsFrom (ConsBelowFn [unit]) [unit] "vx_accept_impl_from"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.ImplFrom
