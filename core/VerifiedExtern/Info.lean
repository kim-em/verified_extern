/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern.Attr
public meta import VerifiedExtern.Attr
public meta import Lean.Elab.Command

/-!
# `#extern_info f`

Prints what the attribute recorded for `f` (PLAN.md, *The attribute*): the symbol, the backend,
the IR signature and its ownership classes, EmitC's C prototype, the spec and prototype, and the
backend's fields (for C: the units, their AST hashes and header records). The build level
(object-built, image-checked, replay-checked) is read from the build directories once the facets
exist.
-/

open Lean Elab Command

public section

namespace VerifiedExtern

/-- `#extern_info f` prints the manifest of a `@[verified_extern]` declaration `f`. -/
syntax (name := externInfo) "#extern_info " ident : command

meta def infoText (m : Manifest) : String :=
  let own := ", ".intercalate (m.signature.own.toList.map (·.toString))
  let fields := m.backendFields.map fun (k, v) => s!"\n  {k}: {v.compress}"
  s!"{m.decl}\n  symbol: {m.symbol}\n  backend: {m.backend}\n  signature: {m.signature.text}\n  \
    ownership: [{own}] → {m.signature.resultOwn}\n  C prototype: {m.cPrototype}\n  \
    spec: {m.spec}\n  prototype: {m.prototype}\n  module: {m.module}" ++
    (match m.compiler with | some c => s!"\n  compiler: {c}" | none => "") ++ String.join fields

@[command_elab externInfo] meta def elabExternInfo : CommandElab := fun stx => do
  let decl ← liftCoreM <| realizeGlobalConstNoOverloadWithInfo stx[1]
  let env ← getEnv
  let some text := (manifestExt.getState env).find? decl
    | throwError "#extern_info: `{decl}` is not a `@[verified_extern]` declaration"
  match Manifest.parse text with
  | .ok m => logInfo (infoText m)
  | .error e => throwError "#extern_info: the manifest of `{decl}` cannot be read: {e}"

end VerifiedExtern
