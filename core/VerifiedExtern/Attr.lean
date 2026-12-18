/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern.Backend
public import VerifiedExtern.Manifest
public meta import VerifiedExtern.Premise
public meta import VerifiedExtern.Backend
public meta import VerifiedExtern.Manifest
public meta import VerifiedExtern.Hygiene
public meta import VerifiedExtern.Signature
public meta import Lean.Compiler.ExternAttr
public meta import Lean.Compiler.ExportAttr
public meta import Lean.Compiler.CSimpAttr
public meta import Lean.Compiler.ImplementedByAttr
public meta import Lean.Util.CollectAxioms
public meta import Lean.Elab.InfoTree.Main
public meta import Lean.Meta.Basic
public meta import Lean.OriginalConstKind
public meta import Lean.AddDecl
public meta import Lean.Compiler.NoncomputableAttr
public meta import Lean.Compiler.InlineAttrs

/-!
# `@[verified_extern spec]`

```
@[verified_extern f.spec] def f := f.prototype
```

The checks shared by every backend (PLAN.md, *The attribute*), in order:
1. `f` is a definition, not universe polymorphic, defined as a constant `P` (its prototype, up to
   eta) other than itself, with the same type; `opaque` externs are migrated to this form
   (decision Q-G a);
2. `spec` is a theorem (not an axiom, and not universe polymorphic), kernel checking is not
   disabled, and `spec` depends only on `propext`, `Classical.choice` and `Quot.sound`;
3. the head of `spec`'s statement is the head constant of a registered backend (`Backend`),
   after the premise `System.Platform.numBits = 64 → …` is stripped, which is accepted only when
   the IR signature has `USize` (as `asm_extern` accepts it for `USize` and `ISize`);
4. neither `f` nor `P` has `@[implemented_by]`, `@[extern]`, `@[export]` or a `@[csimp]` lemma
   visible here (a later module can still add one; the reader re-checks);
5. `f`'s IR signature, as the compiler gives it once `f` is an extern, is classified
   (`VerifiedExtern.Signature`);
6. the backend's own checks (`Backend.check`), which return the symbol;
7. the symbol passes `Hygiene.symbolProblem?` and is not already bound by another verified extern
   in this environment;
8. the ownership list and result class that the statement states, if the backend reports them,
   equal the classification.

It then adds the manifest `f._vx_manifest` and marks `f` as `@[extern "sym"]`. On any error,
everything the attribute and the backend added is discarded.
-/

open Lean Meta

public section

namespace VerifiedExtern

/-- `@[verified_extern spec] def f := f.prototype` makes the compiled code of `f` the foreign
implementation that `spec` proves computes `f.prototype`, while the kernel still sees
`f = f.prototype`. The backend is chosen by the head of `spec`'s statement:
`LeanFFI.LeanCImplements` for C, `AsmExtern.Implements` for assembly. -/
syntax (name := verified_extern) "verified_extern " ("(" &"compiler" " := " ident ") ")? ident : attr

/-- The package default for `@[verified_extern]`'s compiler (PLAN.md, *Compilers and guarantee
levels*), set in the lakefile's Lean options; a declaration's `(compiler := c)` overrides it. -/
meta register_option verified_extern.compiler : String := {
  defValue := ""
  descr := "the default compiler for `@[verified_extern]` C externs (`clang` or `lvcc`); empty for \
    the backend's own default"
}

/-- The manifests added in each module, with their text, for in-Lean tools such as
`#extern_info`, in modules that import the declaration but cannot see the private manifest
definition. The build does not use it: the reader finds manifests by name. -/
meta initialize manifestExt :
    SimplePersistentEnvExtension (Name × String) (NameMap String) ←
  registerSimplePersistentEnvExtension {
    addEntryFn := fun m (d, t) => m.insert d t
    addImportedFn := fun as => as.foldl (fun m es => es.foldl (fun m (d, t) => m.insert d t) m) {}
  }

/-- The symbol of each verified extern in the environment, imported ones included. -/
meta initialize symbolExt : SimplePersistentEnvExtension (String × Name) (Std.HashMap String Name) ←
  registerSimplePersistentEnvExtension {
    addEntryFn := fun m (s, d) => m.insert s d
    addImportedFn := fun as => as.foldl (fun m es => es.foldl (fun m (s, d) => m.insert s d) m) {}
  }

/-- Records one wrong field in the manifest, so that a fixture can show that the reader catches
it. It cannot make any check accept more. -/
meta register_option verified_extern.testing.manifestFault : String := {
  defValue := ""
  descr := "(testing) record one wrong manifest field: `symbol`, `signature`, `cPrototype`, \
    `module`, `decl`, `prototype`, `spec` or `backend`"
}

/-- The manifest with the field named by `verified_extern.testing.manifestFault` changed. -/
meta def Manifest.withFault (m : Manifest) : String → Manifest
  | "symbol" => { m with symbol := m.symbol ++ "_other" }
  | "signature" =>
    { m with signature := { m.signature with params := m.signature.params.map fun p =>
        { p with borrow := !p.borrow } } }
  | "cPrototype" => { m with cPrototype := "void " ++ m.cPrototype }
  | "module" => { m with module := `Other.Module }
  | "decl" => { m with decl := m.decl ++ `other }
  | "prototype" => { m with prototype := m.prototype ++ `other }
  | "spec" => { m with spec := ``trivial }
  | "backend" => { m with backend := `Other.backend }
  | f =>
    -- `spec:N`: record the theorem `N` as the spec.
    if f.startsWith "spec:" then { m with spec := (f.drop 5).toString.toName } else m

/-- The three axioms a spec may use. -/
meta def standardAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

meta def fail {α} (msg : MessageData) : MetaM α := throwError m!"verified_extern: {msg}"

/-- The prototype of `decl`: its value, which must be a constant other than `decl` after
eta-reduction. -/
meta def prototypeOf (decl : Name) (value : Expr) : MetaM Name := do
  match value.eta with
  | .const p _ =>
    if p == decl then fail m!"`{decl}` must be defined as a different function, its prototype"
    return p
  | _ => fail m!"`{decl}` must be defined as its prototype, `def {decl} := P` for a constant `P`, \
      but its value is{indentExpr value}"

/-- A compiler override of `n` visible in `env`. -/
meta def overrideOf? (env : Environment) (n : Name) : Option MessageData :=
  if let some q := Compiler.getImplementedBy? env n then some m!"`@[implemented_by {q}]`"
  else if let some e := (Compiler.CSimp.ext.getState env).map.find? n then
    some m!"the `@[csimp]` lemma `{e.thmName}`"
  else if isExtern env n then some m!"`@[extern]`"
  else if let some x := getExportNameFor? env n then some m!"`@[export {x}]`"
  else none

/-- Check 2: `spec` is a theorem with the standard axioms only. Returns its statement. -/
meta def checkSpec (spec : Name) : MetaM Expr := do
  let env ← getEnv
  let some info := env.find? spec | fail m!"unknown constant `{spec}`"
  unless info.levelParams.isEmpty do fail m!"`{spec}` must not be universe polymorphic"
  unless ← isProp info.type do fail m!"`{spec}` must be a theorem, but its type is not a `Prop`"
  -- A theorem imported from a `module` can appear as an axiom; its original kind is recorded.
  match info with
  | .thmInfo _ => pure ()
  | .axiomInfo _ =>
    unless getOriginalConstKind? env spec matches some .thm do fail m!"`{spec}` is an axiom"
  | _ => fail m!"`{spec}` must be a theorem, but it is declared as a definition"
  if debug.skipKernelTC.get (← getOptions) then
    fail m!"kernel checking is disabled (`debug.skipKernelTC`)"
  -- Under the module system (v4.38), a `module`'s elaborator does not load the proofs of the
  -- theorems it imports, so their axioms cannot be collected here: they are left out, and the
  -- reader, which imports every module at the private level (`Reader.importExact`), collects them
  -- all and refuses a spec it cannot resolve (`checkOne`). Axioms the spec reaches directly, or
  -- through bodies that are loaded, are refused here already.
  let axioms ← collectAxioms spec (onUnresolved := .ignore)
  let bad := axioms.filter (!standardAxioms.contains ·)
  unless bad.isEmpty do
    fail m!"`{spec}` depends on {bad.toList}; only `propext`, `Classical.choice` and \
      `Quot.sound` are allowed"
  return (← instantiateMVars info.type).consumeMData

meta def addVerifiedExtern (decl spec : Name) (compiler? : Option Name := none) : MetaM Unit := do
  let env ← getEnv
  -- 1. The declaration and its prototype.
  let some (.defnInfo info) := env.find? decl | fail m!"`{decl}` must be a definition"
  unless info.levelParams.isEmpty do fail m!"`{decl}` must not be universe polymorphic"
  -- EmitC declares a function named `…._boxed` with more than `closureMaxArgs` parameters as
  -- taking one `lean_object**`, which `Sig.cPrototype` does not describe.
  if decl matches .str _ "_boxed" then
    fail m!"`{decl}` must not be named `_boxed`, the suffix of Lean's boxed variants"
  let proto ← prototypeOf decl info.value
  let some protoInfo := env.find? proto | fail m!"unknown constant `{proto}`"
  unless protoInfo.levelParams.isEmpty do fail m!"the prototype `{proto}` must not be universe polymorphic"
  unless ← isDefEq protoInfo.type info.type do
    fail m!"the prototype `{proto}` has type{indentExpr protoInfo.type}\nbut `{decl}` has type\
      {indentExpr info.type}"
  -- 2. The spec.
  let stmt ← checkSpec spec
  -- The platform premise `System.Platform.numBits = 64 → …` (as `asm_extern` accepts it).
  let (platformPremise, stmt) ← stripPlatformPremise stmt
  -- 3. The backend.
  let some head := stmt.getAppFn.constName?
    | fail m!"the statement of `{spec}` is not an application of a constant:{indentExpr stmt}"
  let backend? ← match ← backendFor? env head with
    | .ok b => pure b
    | .error e => fail m!"{e}"
  let some backend := backend?
    | let heads ← visibleHeads env
      fail m!"no backend is registered for `{head}`, the head of the statement of `{spec}`; \
        the registered heads are {heads}"
  -- 4. Overrides. `@[macro_inline]` would make callers run the prototype instead of the symbol.
  for (n, what) in [(proto, m!"the prototype `{proto}`"), (decl, m!"`{decl}`")] do
    if let some o := overrideOf? env n then
      fail m!"{what} has a compiler override ({o})"
  if Compiler.hasMacroInlineAttribute env decl then
    fail m!"`{decl}` has `@[macro_inline]`, which inlines it into its callers"
  -- The binding must be made before `decl` is compiled (`@[verified_extern]` on the
  -- definition): a standalone `attribute [verified_extern …]` after compilation would leave the
  -- compiled code calling the prototype.
  if (← Compiler.LCNF.getImpureSignature? decl).isSome then
    fail m!"`{decl}` has already been compiled; put `@[verified_extern {spec}]` on its definition"
  if isNoncomputable env decl then
    fail m!"`{decl}` is noncomputable, so it is never compiled"
  -- 5. The IR signature.
  let some impure ← irSignatureAsExtern decl "vx_signature"
    | fail m!"the compiler gives `{decl}` no IR signature"
  let sig ← match Sig.ofImpure impure with
    | .ok s => pure s
    | .error e => fail m!"`{decl}` has an unsupported IR signature: {e}"
  if platformPremise then
    if let some why := platformPremiseProblem? sig.hasUSize then
      fail m!"`{spec}` is stated under `System.Platform.numBits = 64`, but {why} \
        (`{decl}` : `{sig.text}`); state it without the premise"
  -- 6. The backend's checks.
  -- An explicit choice must be one the backend offers; the package default applies only to a
  -- backend that offers a choice.
  if let some c := compiler? then
    unless backend.compilers.contains c do
      fail m!"the {backend.name} backend cannot build with the compiler `{c}` (it offers \
        {backend.compilers})"
  let dflt := verified_extern.compiler.get (← getOptions)
  let compiler? := compiler? <|>
    (if backend.compilers.isEmpty || dflt.isEmpty then none else some dflt.toName)
  let resp ← backend.check { decl, spec, prototype := proto, stmt, platformPremise, sig, compiler? }
  if let some c := compiler? then
    unless resp.compiler? == some c do
      fail m!"the {backend.name} backend did not build `{decl}` with the compiler `{c}` asked for"
  -- 7. The symbol.
  let sym := resp.symbol
  if let some why := Hygiene.symbolProblem? sym backend.symbolPrefix then
    fail m!"the symbol `{sym}` is not allowed: {why}"
  if let some other := (symbolExt.getState (← getEnv)).get? sym then
    fail m!"the symbol `{sym}` is already bound to `{other}`"
  -- 8. Ownership.
  if let some own := resp.own? then
    unless own == sig.own do
      fail m!"`{spec}` states the ownership list {own.toList.map (·.toString)}, but the compiler \
        passes the arguments of `{decl}` as {sig.own.toList.map (·.toString)} (`{sig.text}`)"
  if let some r := resp.resultOwn? then
    unless r == sig.resultOwn do
      fail m!"`{spec}` states a {r} result, but the compiler returns {sig.resultOwn} \
        (`{sig.text}`)"
  -- The manifest and the registration.
  let m : Manifest := {
    module := (← getEnv).mainModule, decl, prototype := proto, spec, backend := backend.id,
    symbol := sym, signature := sig, cPrototype := sig.cPrototype sym, compiler := resp.compiler?,
    backendFields := resp.fields }
  let m := m.withFault (verified_extern.testing.manifestFault.get (← getOptions))
  let mname := manifestName decl
  addDecl (.defnDecl {
    name := mname, levelParams := [], type := mkConst ``String, value := mkStrLit m.render,
    hints := .opaque, safety := .safe })
  modifyEnv (addNoncomputable · mname)
  modifyEnv (manifestExt.addEntry · (decl, m.render))
  modifyEnv (symbolExt.addEntry · (sym, decl))
  match externAttr.setParam (← getEnv) decl { entries := [.standard `all sym] } with
  | .ok env => setEnv env
  | .error e => fail m!"{e}"

meta initialize registerBuiltinAttribute {
  name := `verified_extern
  ref := by exact decl_name%
  descr := "implement a definition by a foreign implementation proved to compute it"
  applicationTime := .afterTypeChecking
  add := fun decl stx kind => do
    unless kind == .global do throwError "verified_extern: the attribute must be global"
    let spec ← Elab.realizeGlobalConstNoOverloadWithInfo stx[2]
    -- A compiler is a label, not a reference: a macro's selector is read without its scopes.
    let compiler? := if stx[1].isNone then none else some stx[1][3].getId.eraseMacroScopes
    let env ← getEnv
    try withoutExporting (addVerifiedExtern decl spec compiler?).run'
    catch e => setEnv env; throw e
}

end VerifiedExtern
