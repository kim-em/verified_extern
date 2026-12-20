/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTools.Reader
import VerifiedExternC.Statement

/-! What the C backend's reader (`verified_extern_c_read`) and unit lister
(`verified_extern_c_units`) share: the validator and the manifest's unit names. -/

open Lean Meta VerifiedExtern VerifiedExtern.Reader

namespace VerifiedExternC

/-- The backend's id (`VerifiedExternC.backend`). -/
def backendId : Name := `VerifiedExternC.c

/-- The id of its `LeanCImplementsFrom` registration (`VerifiedExternC.backendFrom`). -/
def backendFromId : Name := `VerifiedExternC.cFrom

/-- The manifest's unit constants (`Statement.fields`, core's `nameFromJson?`). -/
def manifestUnits (m : Manifest) : Except String (Array Name) := do
  let some (_, .arr us) := m.backendFields.find? (·.1 == "units")
    | throw s!"the manifest of `{m.decl}` records no units"
  us.mapM fun u => match nameFromJson? u with
    | .ok n => pure n
    | .error e => throw s!"the manifest of `{m.decl}` records a unit that is not a name: {e}"

/-- The C backend's validator. It re-derives the binding from the spec's statement in the final
environment (`Statement.decode`, as the backend does in the attribute) and compares it with the
manifest: the symbol, the units with their files and source hashes, the scalar signature, the
spec's signature and declaration (`Statement.checkDecl`) and the compiler (`clang` or `lvcc`). -/
def cValidator : Validator where
  id := backendId
  symbolPrefix := VerifiedExternC.symbolPrefix
  check env m stmt _ := do
    let s ← match ← (runMeta env (Statement.decode stmt) |>.toBaseIO) with
      | .ok s => pure s
      | .error e => throw s!"the spec `{m.spec}` of `{m.decl}`: {e}"
    if let some u := s.foreignUnit? env m.decl then
      throw s!"the unit `{u}` of `{m.decl}` is declared in another module; milestone 1's units \
        must be declared in the binding's own module"
    unless s.symbol == m.symbol do
      throw s!"the spec `{m.spec}` states the symbol `{s.symbol}`, but the manifest of `{m.decl}` \
        records `{m.symbol}`"
    for (k, v) in s.fields do
      unless m.backendFields.lookup k == some v do
        throw s!"the spec `{m.spec}` gives the {k} {v.compress}, but the manifest of `{m.decl}` \
          records {(m.backendFields.lookup k).map (·.compress)}"
    if let .error e := scalarOnly m.signature then throw s!"`{m.decl}`: {e}"
    if let some e ← (runMeta env do (← s.checkDecl m.decl).mapM (·.toString) : IO _) then
      throw s!"the spec `{m.spec}` of `{m.decl}`: {e}"
    unless m.compiler == some `clang || m.compiler == some `lvcc do
      throw s!"`{m.decl}` records the compiler {m.compiler}; the C backend builds with `clang` or \
        `lvcc` only"

/-- The validator of `LeanCImplementsFrom` bindings: the same checks (the reader checks that the
statement's head is the one this id is registered for). -/
def cFromValidator : Validator := { cValidator with id := backendFromId }

/-- The C backend's validators. -/
def cValidators : List Validator := [cValidator, cFromValidator]

end VerifiedExternC
