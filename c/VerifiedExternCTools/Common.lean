/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTools.Reader
import VerifiedExtern.C.Statement

/-! What the C backend's validator and unit lister share. -/

open Lean Meta VerifiedExtern VerifiedExtern.Reader

namespace VerifiedExtern.C

/-- The backend's id (`VerifiedExtern.C.backend`). -/
def backendId : Name := `VerifiedExtern.C.c

/-- The manifest `mname`'s text, if it is a string literal definition. -/
def manifestText? (env : Environment) (mname : Name) : Option String :=
  match env.find? mname with
  | some (.defnInfo { type := .const ``String [], value := .lit (.strVal t), levelParams := [], .. }) =>
    some t
  | _ => none

/-- The manifest's unit constants (`Statement.fields`). -/
def manifestUnits (m : Manifest) : Except String (Array Name) := do
  let some (_, .arr us) := m.backendFields.find? (·.1 == "units")
    | throw s!"the manifest of `{m.decl}` records no units"
  us.mapM fun
    | .str s => pure s.toName
    | _ => throw s!"the manifest of `{m.decl}` records a unit that is not a name"

end VerifiedExtern.C
