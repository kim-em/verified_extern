/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL (scripts/c-backend.sh): the decoder refuses `LeanCImplementsFrom` and
`LeanCImplements` at the wrong arity. No elaborated statement has the wrong arity (an
application of either that is a `Prop` has all its arguments), so this fixture runs the decoder
(`Statement.decode`, as the attribute, the reader and the replay run it) on statements built by
hand from a well-formed one: `From` without its `Inv`, and plain `LeanCImplements` with an extra
first argument. -/

open Lean Meta

namespace Reject.FromArity

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "scalar.c" using "c.json"

def Inv : LeanFFI.StandIn.Mem → Prop := fun _ => True

theorem f.spec : LeanFFI.LeanCImplementsFrom Inv [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

-- `LeanCImplementsFrom units sym spec`: three arguments.
run_meta do
  let args := (← getConstInfo ``f.spec).type.getAppArgs
  discard <| VerifiedExternC.Statement.decode
    (mkAppN (mkConst ``LeanFFI.LeanCImplementsFrom) (args.extract 1 4))

-- `LeanCImplements Inv units sym spec`: four arguments.
run_meta do
  let args := (← getConstInfo ``f.spec).type.getAppArgs
  discard <| VerifiedExternC.Statement.decode (mkAppN (mkConst ``LeanFFI.LeanCImplements) args)

end Reject.FromArity
