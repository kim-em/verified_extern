/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern.Signature

/-!
# The backend registry

A backend is the code that checks one kind of statement: `LeanFFI.LeanCImplements` for C (the
`c` package) or `AsmExtern.Implements` for assembly (registered by `asm_extern`, decision Q-C).
`core` knows no backend. A backend registers from an initializer of its module,

```
meta initialize registerBackend { id := `LeanFFI.c, name := "c", head := ``LeanFFI.LeanCImplements,
  module := `VerifiedExtern.C.Backend, check := ... }
```

and `@[verified_extern spec]` dispatches on the head constant of `spec`'s statement. Initializers of
imported modules run when a module is elaborated, so the registry holds exactly the backends of
the imported modules, as Lean's own attribute table does (`registerBuiltinAttribute`). Evaluating a
registered declaration instead (`KeyedDeclsAttribute`, `evalConst`) needs `unsafe` code, which the
ground rules exclude.

Backends are trusted (docs/TRUST.md, when written): a backend that accepted a wrong statement
would make the attribute accept it. The manifest records the backend's `id`, and the reader
accepts only the backends it knows.
-/

open Lean

public section

namespace VerifiedExtern

/-- What the attribute hands a backend: everything the shared checks have established. -/
structure Request where
  /-- The declaration `f` being bound. -/
  decl : Name
  /-- The spec theorem. -/
  spec : Name
  /-- `f`'s prototype `P` (`def f := P`). -/
  prototype : Name
  /-- The spec's statement, with metavariables instantiated and metadata removed, and without the
  platform premise. Its head is the backend's key. -/
  stmt : Expr
  /-- Whether the spec is stated under `System.Platform.numBits = 64 → …`, which the attribute has
  stripped; it is accepted only for a signature with `USize` (`USize` or `ISize` in Lean). -/
  platformPremise : Bool
  /-- `f`'s IR signature, classified. -/
  sig : Sig

/-- What a backend returns. -/
structure Response where
  /-- The C symbol, which the attribute checks (`Hygiene`) and registers as `@[extern sym]`. -/
  symbol : String
  /-- The ownership list that the statement states, if the backend's statement has one
  (`LeanFnSpec.own`); the attribute requires it to equal the classification. -/
  own? : Option (Array Own) := none
  /-- The result's ownership class the statement states, if any. -/
  resultOwn? : Option Own := none
  /-- The backend's manifest fields (for C: the unit constants, their AST hashes and header
  records). -/
  fields : List (String × Json) := []

/-- A backend. -/
structure Backend where
  /-- The backend's identity, recorded in the manifest and checked by the reader against the
  backends it knows. -/
  id : Name
  /-- A short name for messages: `c`, `asm`. -/
  name : String
  /-- The head constant of the statements it checks. -/
  head : Name
  /-- The module that registers it. The attribute uses it only where the environment imports this
  module: the registry is per process, and a process can elaborate several environments. -/
  module : Name
  /-- A reserved symbol prefix that this backend owns and may use (`asm_extern_` for
  `asm_extern`); no other backend may. -/
  ownedPrefix : Option String := none
  /-- The backend's checks. They may add declarations (certificates) to the environment; on any
  error the attribute discards everything added. -/
  check : Request → MetaM Response

instance : Inhabited Backend :=
  ⟨{ id := .anonymous, name := "", head := .anonymous, module := .anonymous, check := fun _ => throwError "no backend" }⟩

/-- The registry: head constant to backend. -/
meta initialize backendsRef : IO.Ref (NameMap Backend) ← IO.mkRef {}

/-- Register a backend. Two backends for one head constant are an error. -/
meta def registerBackend (b : Backend) : IO Unit := do
  if let some old := (← backendsRef.get).find? b.head then
    throw <| IO.userError s!"verified_extern: backends `{old.id}` and `{b.id}` are both \
      registered for `{b.head}`"
  backendsRef.modify (·.insert b.head b)

/-- The backend for statements with head `head`, if one is registered. -/
meta def backendFor? (head : Name) : IO (Option Backend) :=
  return (← backendsRef.get).find? head

/-- The registered head constants. -/
meta def registeredHeads : IO (List Name) :=
  return (← backendsRef.get).toList.map (·.1)

end VerifiedExtern
