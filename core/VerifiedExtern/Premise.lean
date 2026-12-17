/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import Lean.Meta.Basic

/-!
# The platform premise

`asm_extern` accepts specs of `USize` and `ISize` signatures stated under
`System.Platform.numBits = 64 → …`. The attribute and the reader both strip it with
`stripPlatformPremise`, which recognises it up to definitional equality (so
`abbrev Is64 := System.Platform.numBits = 64` is the same premise), and accept it only when the
elaborating Lean is 64-bit and the signature has `USize`.
-/

open Lean Meta

public section

namespace VerifiedExtern

/-- `System.Platform.numBits = 64`. -/
def platformPremiseType : Expr :=
  mkApp3 (mkConst ``Eq [1]) (mkConst ``Nat) (mkConst ``System.Platform.numBits) (mkNatLit 64)

/-- Strip a leading non-dependent premise `System.Platform.numBits = 64`: whether it was there,
and the rest of the statement (metadata removed). -/
def stripPlatformPremise (stmt : Expr) : MetaM (Bool × Expr) := do
  match stmt.consumeMData with
  | .forallE _ a b _ =>
    if !b.hasLooseBVars && (← isDefEq a platformPremiseType) then
      return (true, b.consumeMData)
    return (false, stmt.consumeMData)
  | s => return (false, s)

/-- Why the premise is not accepted here, if it is not: the elaborating Lean must be 64-bit, and
the signature must have `USize`. -/
def platformPremiseProblem? (hasUSize : Bool) : Option String :=
  if System.Platform.numBits != 64 then
    some s!"this Lean reports `System.Platform.numBits = {System.Platform.numBits}`"
  else if !hasUSize then
    some "the IR signature has no `USize`"
  else none

end VerifiedExtern
