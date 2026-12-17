/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExtern.Manifest
import VerifiedExtern.Hygiene
import Lean.Compiler.ExternAttr
import Lean.Compiler.ExportAttr
import Lean.Compiler.CSimpAttr
import Lean.Compiler.ImplementedByAttr
import Lean.Util.CollectAxioms
import Lean.Util.Path
import Lean.OriginalConstKind

/-!
# `verified_extern_read`: the reader

```
verified_extern_read --backend <id>... -- <module>...
```

Imports the modules (from the search path, `LEAN_PATH`) and checks every verified extern in them
against the final environment, independently of the attribute (PLAN.md, *IR signatures*, *The
reader*). The checks are on the compiled modules, so they see what was added after the attribute
ran, in the same module or a later one:
1. every manifest `X._vx_manifest` is a string literal definition that parses, records `X` and the
   module that declares it, and a backend given with `--backend`;
2. `X` is a definition whose value is the manifest's prototype up to eta, with exactly one extern
   entry, `standard all S`, where `S` is the manifest's symbol and passes the hygiene check;
3. neither `X` (beyond that entry) nor the prototype has `@[implemented_by]`, `@[export]`, a
   `@[csimp]` lemma or an extern registration;
4. the manifest's spec is a theorem that mentions `X` or its prototype, whose axioms are the
   standard three (which statement it is, is the backend's check, made by the attribute);
5. `X`'s final IR signature (`getImpureSignature?`) classifies to the manifest's signature, and
   EmitC's prototype for it is the manifest's;
6. every symbol is bound once: no two manifests share one, and no other declaration of the
   environment is an extern or export with that name; and every `standard` extern entry of the
   modules read that is not a verified one names a different symbol.

It prints one line per checked extern and exits with 1 at the first failure.
-/

open Lean VerifiedExtern

def standardAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

structure Checked where
  decl : Name
  symbol : String

def runCore {α} (env : Environment) (x : CoreM α) : IO α := do
  let (a, _) ← x.toIO { fileName := "<verified_extern_read>", fileMap := default } { env }
  return a

/-- The `@[csimp]` replacements of every imported module, from the modules' stored entries (the
extension's state is not loaded: the reader runs no initializer of the modules it reads). -/
def csimpEntries (env : Environment) : NameMap Name := Id.run do
  let mut m : NameMap Name := {}
  for i in [0:env.header.moduleNames.size] do
    for e in Compiler.CSimp.ext.ext.getModuleEntries env i (level := .private) do
      match e with
      | .global e | .scoped _ e => m := m.insert e.fromDeclName e.thmName
  return m

def checkOne (env : Environment) (csimp : NameMap Name) (backends : List Name) (mod : Name)
    (mname : Name) : ExceptT String IO Checked := do
  let x := mname.getPrefix
  let text ← match env.find? mname with
    | some (.defnInfo { type := .const ``String [], value := .lit (.strVal t), levelParams := [], .. }) =>
      pure t
    | _ => throw s!"`{mname}` is not a string literal definition"
  let m ← match Manifest.parse text with
    | .ok m => pure m
    | .error e => throw s!"the manifest of `{x}` cannot be read: {e}"
  unless m.decl == x do throw s!"`{mname}` records the declaration `{m.decl}`"
  unless m.module == mod do throw s!"the manifest of `{x}` records the module `{m.module}`, but it is in `{mod}`"
  unless backends.contains m.backend do
    throw s!"the manifest of `{x}` records the backend `{m.backend}`, which is not one of {backends}"
  -- 2. The declaration.
  let some (.defnInfo d) := env.find? x | throw s!"`{x}` is not a definition"
  unless (match d.value.eta with | .const p _ => p == m.prototype | _ => false) do
    throw s!"`{x}` is not defined as its recorded prototype `{m.prototype}`"
  if let some why := Hygiene.symbolProblem? m.symbol then
    throw s!"the symbol `{m.symbol}` of `{x}` is not allowed: {why}"
  match getExternAttrData? env x with
  | some { entries := [.standard `all s] } =>
    unless s == m.symbol do
      throw s!"`{x}` is registered as the extern `{s}`, but its manifest records `{m.symbol}`"
  | _ => throw s!"`{x}` must have exactly one extern entry, `standard all {m.symbol}`"
  -- 3. Overrides.
  for n in [x, m.prototype] do
    if let some q := Compiler.getImplementedBy? env n then
      throw s!"`{n}` has `@[implemented_by {q}]`"
    if let some t := csimp.find? n then
      throw s!"`{n}` is replaced by the `@[csimp]` lemma `{t}`"
    if let some e := getExportNameFor? env n then
      throw s!"`{n}` has `@[export {e}]`"
  if isExtern env m.prototype then
    throw s!"the prototype `{m.prototype}` of `{x}` is an extern"
  -- 4. The spec.
  let some s := env.find? m.spec | throw s!"the spec `{m.spec}` of `{x}` is not in the environment"
  -- A theorem imported from a `module` can appear as an axiom; its original kind is recorded.
  unless s matches .thmInfo _ || getOriginalConstKind? env m.spec matches some .thm do
    throw s!"the spec `{m.spec}` of `{x}` is not a theorem"
  unless (s.type.find? fun e => e.isConstOf x || e.isConstOf m.prototype).isSome do
    throw s!"the spec `{m.spec}` of `{x}` does not mention `{x}` or its prototype"
  let axioms : Array Name ← (runCore env (collectAxioms m.spec) : IO _)
  let bad := axioms.filter (!standardAxioms.contains ·)
  unless bad.isEmpty do throw s!"the spec `{m.spec}` of `{x}` depends on {bad.toList}"
  -- 5. The final IR signature.
  let some fs ← (runCore env (Compiler.LCNF.getImpureSignature? x) : IO _)
    | throw s!"`{x}` has no IR signature (it was not compiled)"
  let sig ← match Sig.ofImpure fs with
    | .ok s => pure s
    | .error e => throw s!"`{x}` has an unsupported final IR signature: {e}"
  unless sig == m.signature do
    throw s!"the final IR signature of `{x}` is `{sig.text}`, but its manifest records `{m.signature.text}`"
  unless sig.cPrototype m.symbol == m.cPrototype do
    throw s!"the manifest of `{x}` records the C prototype `{m.cPrototype}`, but EmitC declares \
      `{sig.cPrototype m.symbol}`"
  return { decl := x, symbol := m.symbol }

def usage : String := "usage: verified_extern_read --backend <id>... -- <module>..."

def main (args : List String) : IO UInt32 := do
  let rec parse : List String → List Name → Except String (List Name × List Name)
    | "--backend" :: b :: rest, bs => parse rest (b.toName :: bs)
    | "--" :: mods, bs => .ok (bs, mods.map String.toName)
    | a :: _, _ => .error s!"unexpected argument `{a}`; {usage}"
    | [], _ => .error usage
  let (backends, mods) ← match parse args [] with
    | .ok r => pure r
    | .error e => IO.eprintln e; return 2
  if mods.isEmpty then IO.eprintln usage; return 2
  initSearchPath (← findSysroot)
  let env ← importModules (mods.toArray.map ({ module := · })) {}
  let csimp := csimpEntries env
  let mut checked : Array Checked := #[]
  for mod in mods do
    let some idx := env.getModuleIdx? mod | IO.eprintln s!"module `{mod}` not imported"; return 1
    let names := env.header.moduleData[idx.toNat]!.constNames
    for n in names do
      if (match n with | .str _ s => s == manifestSuffix | _ => false) then
        match ← (checkOne env csimp backends mod n).run with
        | .ok c =>
          IO.println s!"verified_extern_read: {mod}: {c.decl} as {c.symbol}: ok"
          checked := checked.push c
        | .error e => IO.eprintln s!"verified_extern_read: {mod}: {e}"; return 1
  -- 6. Symbols.
  let mut bound : Std.HashMap String Name := {}
  for c in checked do
    if let some d := bound.get? c.symbol then
      IO.eprintln s!"verified_extern_read: the symbol `{c.symbol}` is bound to both `{d}` and `{c.decl}`"
      return 1
    bound := bound.insert c.symbol c.decl
  for (n, _) in env.constants.toList do
    let other : Option String :=
      match getExternAttrData? env n with
      | some { entries := es } => es.findSome? fun
          | .standard _ s => if bound.contains s then some s else none
          | _ => none
      | none => (getExportNameFor? env n).bind fun e =>
          if bound.contains e.toString then some e.toString else none
    if let some s := other then
      if bound.get? s != some n then
        IO.eprintln s!"verified_extern_read: `{n}` also binds the verified symbol `{s}` (of `{bound.get! s}`)"
        return 1
  IO.println s!"verified_extern_read: {checked.size} externs checked"
  return 0
