/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern.Signature

/-!
# The manifest

One manifest per bound declaration `f` (PLAN.md, *Freeze, manifest and build*), stored as the
string literal definition `f._vx_manifest`, a JSON object. The reader finds manifests by name in
the imported environment, as `asm_extern`'s reader does, so that no environment-extension state is
trusted. The shared fields are written here; the backend adds its own under `backendFields` (for C:
the unit constants, their AST hashes and header records).
-/

open Lean

public section

namespace VerifiedExtern

/-- The format tag of the manifest. -/
def manifestFormat : String := "verified_extern-manifest-1"

/-- The suffix of the manifest's name: `f._vx_manifest`. -/
def manifestSuffix : String := "_vx_manifest"

def manifestName (decl : Name) : Name := decl.str manifestSuffix

structure Manifest where
  module : Name
  decl : Name
  prototype : Name
  spec : Name
  /-- `Backend.id`. -/
  backend : Name
  symbol : String
  signature : Sig
  /-- EmitC's declaration of the extern (`Sig.cPrototype`). -/
  cPrototype : String
  backendFields : List (String × Json)
  deriving Inhabited

namespace Manifest

def toJson (m : Manifest) : Json :=
  Json.mkObj [
    ("format", manifestFormat),
    ("module", m.module.toString),
    ("decl", m.decl.toString),
    ("prototype", m.prototype.toString),
    ("spec", m.spec.toString),
    ("backend", m.backend.toString),
    ("symbol", m.symbol),
    ("signature", m.signature.toJson),
    ("ownership", Json.arr (m.signature.own.map (Json.str ·.toString))),
    ("result", m.signature.resultOwn.toString),
    ("cPrototype", m.cPrototype),
    ("backendFields", Json.mkObj m.backendFields)]

def render (m : Manifest) : String := m.toJson.compress

/-- Parse a manifest, strictly: the format must match and the derived fields (`ownership`,
`result`) must agree with the signature. -/
def parse (s : String) : Except String Manifest := do
  let j ← Json.parse s
  let fmt ← j.getObjValAs? String "format"
  unless fmt == manifestFormat do throw s!"unknown manifest format `{fmt}`"
  let name (k : String) : Except String Name := do
    return (← j.getObjValAs? String k).toName
  let signature ← Sig.fromJson? (← j.getObjVal? "signature")
  let own ← j.getObjValAs? (Array String) "ownership"
  unless own == signature.own.map (·.toString) do
    throw "the ownership list does not match the signature"
  unless (← j.getObjValAs? String "result") == signature.resultOwn.toString do
    throw "the result class does not match the signature"
  let .obj fs ← j.getObjVal? "backendFields" | throw "`backendFields` is not an object"
  return {
    module := ← name "module", decl := ← name "decl", prototype := ← name "prototype",
    spec := ← name "spec", backend := ← name "backend",
    symbol := ← j.getObjValAs? String "symbol", signature,
    cPrototype := ← j.getObjValAs? String "cPrototype",
    backendFields := fs.toList }

end Manifest

end VerifiedExtern
