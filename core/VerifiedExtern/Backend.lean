/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern.Signature
public meta import Lean.Environment
public meta import Lean.Elab.Command

/-!
# The backend registry

A backend is the code that checks one kind of statement: `LeanFFI.LeanCImplements` for C (the
`c` package) or `AsmExtern.Implements` for assembly (registered by `asm_extern`, decision Q-C).
`core` knows no backend. A backend registers from an initializer of its module,

```
meta initialize registerBackend { id := `LeanFFI.c, name := "c", head := ``LeanFFI.LeanCImplements,
  module := `VerifiedExtern.C.Backend, check := ... }
verified_extern_backend LeanFFI.c for LeanFFI.LeanCImplements
```

The command records the registration in the module's own `.olean` (`backendRegExt`); the attribute
uses a backend only if the environment's artifact for its module recorded it, and the reader
requires the same for each manifest's backend. The callback itself is per process, and one process
can load two workspaces whose modules of the same name are different artifacts.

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
  /-- The verified prefix this backend owns (`Hygiene.verifiedPrefixes`: `vx_` for C,
  `asm_extern_` for assembly). Its symbols must begin with it. -/
  symbolPrefix : String
  /-- The backend's checks. They may add declarations (certificates) to the environment; on any
  error the attribute discards everything added. -/
  check : Request → MetaM Response

instance : Inhabited Backend :=
  ⟨{ id := .anonymous, name := "", head := .anonymous, module := .anonymous, symbolPrefix := "", check := fun _ => throwError "no backend" }⟩

/-- The registry: head constant to the backends registered for it in this process. -/
meta initialize backendsRef : IO.Ref (NameMap (List Backend)) ← IO.mkRef {}

/-- Register a backend. -/
meta def registerBackend (b : Backend) : IO Unit :=
  backendsRef.modify fun m => m.insert b.head (b :: (m.find? b.head).getD [])

/-- The registrations a module records, as `(id, head)`: the command `verified_extern_backend`. -/
meta initialize backendRegExt : SimplePersistentEnvExtension (Name × Name) Unit ←
  registerSimplePersistentEnvExtension {
    addEntryFn := fun _ _ => ()
    addImportedFn := fun _ => ()
  }

/-- `verified_extern_backend id for head` records, in this module, that it registers the backend
`id` for statements with head `head` (with `meta initialize registerBackend`). -/
syntax (name := backendCmd) "verified_extern_backend " ident " for " ident : command

open Elab Command in
@[command_elab backendCmd] meta def elabBackendCmd : CommandElab := fun stx => do
  let head ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo stx[3]
  modifyEnv (backendRegExt.addEntry · (stx[1].getId, head))

/-- Whether `env`'s artifact for module `mod` records the registration of `id` for `head`. -/
meta def registeredIn (env : Environment) (mod id head : Name) : Bool :=
  match env.getModuleIdx? mod with
  | some i => (backendRegExt.getModuleEntries env i).contains (id, head)
  | none => false

/-- The backends for statements with head `head` that `env` can see: those whose registering
module it imports, in an artifact that records the registration. Two of them is an error; the process may hold others, from environments that
imported other modules. -/
meta def backendFor? (env : Environment) (head : Name) : IO (Except String (Option Backend)) := do
  let visible := (((← backendsRef.get).find? head).getD []).filter
    fun b => registeredIn env b.module b.id b.head
  return match visible with
    | [] => .ok none
    | [b] => .ok (some b)
    | bs => .error s!"backends {bs.map (·.id)} are all registered for `{head}`"

/-- The head constants with a backend that `env` can see. -/
meta def visibleHeads (env : Environment) : IO (List Name) := do
  return (← backendsRef.get).toList.filterMap fun (h, bs) =>
    if bs.any (fun b => registeredIn env b.module b.id b.head) then some h else none

end VerifiedExtern
