/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL (scripts/c-backend.sh): the decoder refuses `LeanCImplements` with four arguments (an
extra first one), built by hand from a well-formed `LeanCImplementsFrom` statement, as
`Reject.FromArity` does for the other head. Its one error is this case's. -/

open Lean Meta

namespace Reject.ImplementsArity

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "scalar.c" using "c.json"

def Inv : LeanFFI.StandIn.Mem → Prop := fun _ => True

theorem f.spec : LeanFFI.LeanCImplementsFrom Inv [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

run_meta do
  let args := (← getConstInfo ``f.spec).type.getAppArgs
  discard <| VerifiedExternC.Statement.decode (mkAppN (mkConst ``LeanFFI.LeanCImplements) args)

end Reject.ImplementsArity
