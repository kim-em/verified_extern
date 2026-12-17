/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lean

/-!
# The semantic audit (PLAN.md, *Ground rules*)

`lake env lean --run AxiomAudit.lean [--prefix P]... <root>... -- <module>...` imports the given
built modules and
checks every declaration of every imported module under one of the roots (a root `R` covers `R`
and `R.*`):

- it is not an axiom (a theorem that a `module` imports without its proof is recorded as one, with
  its original kind; those are checked where they are declared);
- its axioms (`collectAxioms`) are the standard three only, so no `sorry`, native evaluation
  (`Lean.ofReduceBool`, `Lean.trustCompiler`) or project axiom reaches it, however it was spelled;
- it has no `@[implemented_by]`, other than Lean's own: the `T.ctorIdx` that Lean generates for an
  inductive type `T`, implemented by `T.ctorIdx._impl`, recognised by both bodies
  (`isGeneratedCtorIdx`);
- every extern entry it has is a `standard` one whose symbol begins with one of the given
  prefixes: those of the backends whose readers run on the same modules (in CI, `asm_extern_` for
  phase0 and `vx_` for core's test backend). With no `--prefix`, no extern is allowed.

This is the gate; `scripts/audit.sh` is a fast textual pre-check of the sources.
-/

open Lean

def standardAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]
/-- The body under all leading lambdas. -/
partial def lambdaBody : Expr → Expr
  | .lam _ _ b _ => lambdaBody b
  | e => e

/-- Whether `c` (`t.ctorIdx`) and `q` (`t.ctorIdx._impl`) are what Lean generates for the inductive
`t` (`Lean.Meta.mkCtorIdx`), checked by their bodies, not their names (a module can turn the
generation off with `genCtorIdx` and write both itself): `c` is `t.casesOn` whose alternatives
return each constructor's index in order, and `q` is `getObjTagNat` of the last argument, the
discriminant. -/
def isGeneratedCtorIdx (env : Environment) (t c q : Name) : Bool := Id.run do
  let some (.inductInfo info) := env.find? t | return false
  let some (.defnInfo cd) := env.find? c | return false
  let some (.defnInfo qd) := env.find? q | return false
  -- `fun params indices x => t.casesOn params motive indices x alts`, with each parameter,
  -- index and the major premise `x` the binder it is, and `x` the last.
  let n := info.numParams + info.numIndices + 1
  let binders := Id.run do
    let mut k := 0
    let mut e := cd.value
    while e matches .lam .. do k := k + 1; e := e.bindingBody!
    return k
  unless binders == n do return false
  let body := lambdaBody cd.value
  unless body.getAppFn.isConstOf (mkCasesOnName t) do return false
  let args := body.getAppArgs
  unless args.size == info.numParams + 1 + info.numIndices + 1 + info.numCtors do return false
  for i in [0:info.numParams] do
    unless args[i]! == .bvar (n - 1 - i) do return false
  for j in [0:info.numIndices] do
    unless args[info.numParams + 1 + j]! == .bvar (n - 1 - info.numParams - j) do return false
  unless args[info.numParams + 1 + info.numIndices]! == .bvar 0 do return false
  -- One constructor: Lean generates `0`, with `macro_inline`, not `implemented_by`.
  unless info.numCtors != 1 do return false
  let alts := args.extract (args.size - info.numCtors) args.size
  for h : i in [0:alts.size] do
    unless lambdaBody alts[i] == mkRawNatLit i do return false
  let impl := lambdaBody qd.value
  return impl.isAppOfArity ``getObjTagNat 2 && impl.appArg! == .bvar 0

/-- `--prefix P` options, then the rest. -/
partial def prefixes : List String → List String × List String
  | "--prefix" :: p :: rest => let (ps, r) := prefixes rest; (p :: ps, r)
  | rest => ([], rest)

def main (args : List String) : IO UInt32 := do
  let (verifiedPrefixes, args) := prefixes args
  if verifiedPrefixes.any (·.isEmpty) then
    IO.eprintln "axiom-audit: an empty --prefix would allow every extern"; return 2
  let (roots, mods) := args.span (· != "--")
  let mods := mods.drop 1
  if roots.isEmpty || mods.isEmpty then
    IO.eprintln "usage: AxiomAudit.lean [--prefix P]... <root>... -- <module>..."; return 2
  let roots := roots.map String.toName
  initSearchPath (← findSysroot)
  let env ← importModules (mods.toArray.map fun m => { module := m.toName }) {}
  let covered (m : Name) := roots.any (·.isPrefixOf m)
  let mut bad := 0
  let mut n := 0
  for h : idx in [0:env.header.moduleNames.size] do
    let mod := env.header.moduleNames[idx]
    unless covered mod do continue
    for c in env.header.moduleData[idx]!.constNames do
      n := n + 1
      let report (msg : String) : IO Unit := IO.eprintln s!"axiom-audit: {mod}: `{c}` {msg}"
      if let some (.axiomInfo _) := env.find? c then
        unless getOriginalConstKind? env c matches some .thm do
          report "is an axiom"; bad := bad + 1
      let (axs, _) ← (collectAxioms c : CoreM _).toIO
        { fileName := "<axiom-audit>", fileMap := default } { env }
      let other := axs.filter fun a => !standardAxioms.contains a && a != c
      unless other.isEmpty do report s!"depends on {other.toList}"; bad := bad + 1
      if let some q := Compiler.getImplementedBy? env c then
        -- Lean's own: `T.ctorIdx` for an inductive `T`, which Lean generates (a declaration of
        -- that name written by hand would clash with it), implemented by `T.ctorIdx._impl`.
        let generated := match c with
          | .str t "ctorIdx" => q == c.str "_impl" && isGeneratedCtorIdx env t c q
          | _ => false
        unless generated do report s!"has `@[implemented_by {q}]`"; bad := bad + 1
      if let some d := getExternAttrData? env c then
        for e in d.entries do
          match e with
          | .standard _ s =>
            unless verifiedPrefixes.any (s.startsWith ·) do
              report s!"has the extern entry `{s}`, which is not a verified binding"; bad := bad + 1
          | _ => report "has a non-standard extern entry"; bad := bad + 1
  if bad != 0 then IO.eprintln s!"axiom-audit: {bad} problems"; return 1
  if n == 0 then IO.eprintln "axiom-audit: no declarations under the roots"; return 1
  IO.println s!"axiom-audit: ok ({n} declarations)"
  return 0
