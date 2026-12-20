/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL (scripts/c-backend.sh): the decoder refuses `LeanCImplementsFrom` without its `Inv`
(three arguments). No elaborated statement has the wrong arity (an application that is a `Prop`
has all its arguments), so this fixture runs the decoder (`Statement.decode`, as the attribute,
the reader and the replay run it) on a statement built by hand from a well-formed one. Its one
error is this case's (`Reject.ImplementsArity` is the plain head's). -/

open Lean Meta

namespace Reject.FromArity

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "scalar.c" using "c.json"

def Inv : LeanFFI.StandIn.Mem → Prop := fun _ => True

theorem f.spec : LeanFFI.LeanCImplementsFrom Inv [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

run_meta do
  let args := (← getConstInfo ``f.spec).type.getAppArgs
  discard <| VerifiedExternC.Statement.decode
    (mkAppN (mkConst ``LeanFFI.LeanCImplementsFrom) (args.extract 1 4))

end Reject.FromArity
