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
  inductive type `T`, implemented by `T.ctorIdx._impl`;
- every extern entry it has is a `standard` one whose symbol begins with one of the given
  prefixes: those of the backends whose readers run on the same modules (in CI, `asm_extern_` for
  phase0 and `vx_` for core's test backend). With no `--prefix`, no extern is allowed.

This is the gate; `scripts/audit.sh` is a fast textual pre-check of the sources.
-/

open Lean

def standardAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]
/-- `--prefix P` options, then the rest. -/
partial def prefixes : List String → List String × List String
  | "--prefix" :: p :: rest => let (ps, r) := prefixes rest; (p :: ps, r)
  | rest => ([], rest)

def main (args : List String) : IO UInt32 := do
  let (verifiedPrefixes, args) := prefixes args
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
          | .str t "ctorIdx" => (env.find? t matches some (.inductInfo _)) && q == c.str "_impl"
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
