/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern.Difftest
public meta import VerifiedExtern.Attr
public meta import Lean.Compiler.CSimpAttr
public meta import Lean.Elab.Command
public meta import Lean.Elab.Term
public meta import Lean.Meta.Basic

/-!
# `verified_extern_difftest_main`

`verified_extern_difftest_main` defines `main : IO UInt32` as the difftest
(`VerifiedExtern.Difftest.runAll`) of every `@[verified_extern]` binding in the environment: those
of every module the file imports (`manifestExt`). A binding whose parameters and result are all
scalars (`scalarTypes`) gets a `Case` that calls it, and so its foreign symbol, against its
compiled prototype; the others are listed as skipped, with the reason (object arguments are
milestones 2–4).

Each argument is drawn by `Sample.pickAt`: the first calls go through every combination of the
arguments' edge values when there are few enough (`Difftest.runAll`). Not checked here, since they
need the foreign symbol's raw ABI values, which a Lean value cannot carry or reveal (`Float.ofBits`
and `Float.toBits` canonicalise NaNs, and `Bool` results are compared as zero or not): NaN inputs
other than the canonical one, the canonical NaN result an assembly binding must return, and that a
`Bool` result is `0` or `1`. They wait on the C backend's call shims (milestone 1).

The file must not be a `module`, and no `@[csimp]` lemma may replace a binding.

The executable must link every bound symbol's object, as any program importing the bindings must.
-/

open Lean Meta Elab Command Term

public section

namespace VerifiedExtern.DifftestGen

/-- The scalar types the difftest draws (`Difftest.Sample`) and compares (`Difftest.Same`). -/
meta def scalarTypes : List Name :=
  [``UInt8, ``UInt16, ``UInt32, ``UInt64, ``USize, ``Int8, ``Int16, ``Int32, ``Int64, ``ISize,
   ``Bool, ``Char, ``Float, ``Float32]

meta def isScalar (t : Expr) : Bool :=
  match t.consumeMData with
  | .const n [] => scalarTypes.contains n
  | _ => false

/-- `e`'s leading binders, made explicit, so that the generated code applies every argument. -/
meta def explicitBinders : Expr → Expr
  | .lam n t b _ => .lam n t (explicitBinders b) .default
  | e => e

/-- The case for `decl` with prototype `proto`, or why it is skipped. Parameter and result types
are compared after reducible unfolding, so an `abbrev` of a scalar type is a scalar. -/
meta def caseFor (decl proto : Name) : TermElabM (Except String Term) := do
  let info ← getConstInfo decl
  unless info.levelParams.isEmpty do return .error "it is universe polymorphic"
  forallTelescopeReducing info.type fun xs r => do
    let mut tys := #[]
    for x in xs do
      let t ← whnfR (← inferType x)
      unless isScalar t do
        return .error s!"the parameter type `{← ppExpr t}` is not a scalar"
      tys := tys.push t
    let r ← whnfR r
    unless isScalar r do return .error s!"the result type `{← ppExpr r}` is not a scalar"
    let f ← exprToSyntax (explicitBinders (← mkLambdaFVars xs (mkAppN (mkConst decl) xs)))
    let p ← exprToSyntax (explicitBinders (← mkLambdaFVars xs (mkAppN (mkConst proto) xs)))
    let xs : Array Ident := (Array.range tys.size).map fun i => mkIdent (.mkSimple s!"x{i}")
    let tyStx ← tys.mapM exprToSyntax
    let reprs ← xs.mapM fun x => `(toString (repr $x))
    let counts ← tyStx.mapM fun t => `((VerifiedExtern.Difftest.Sample.edges (α := $t)).size)
    let mut body : Term ← `((VerifiedExtern.Difftest.compare [$reprs,*] ($f $xs*) ($p $xs*), g))
    for i in (List.range tys.size).reverse do
      body ← `(let ($(xs[i]!), g) :=
        VerifiedExtern.Difftest.Sample.pickAt (α := $(tyStx[i]!)) (ks.getD $(quote i) 0) g; $body)
    let counts ← `(#[$counts,*])
    let run ← `(fun ks g => $body)
    return .ok (← `(VerifiedExtern.Difftest.Case.mk $(quote decl.toString) $counts $run))

/-- `verified_extern_difftest_main`: define `main` as the difftest of the environment's bindings. -/
syntax (name := difftestMain) "verified_extern_difftest_main" : command

@[command_elab difftestMain] meta def elabDifftestMain : CommandElab := fun _ => do
  let env ← getEnv
  -- A `module` loads none of its private imports' imports, so it would not see their bindings.
  if env.header.isModule then
    throwError "verified_extern_difftest_main: this file is a `module`, which does not see the \
      bindings behind its imports' private imports; use it in a file that is not a module"
  let entries := (manifestExt.getState env).toList
  liftTermElabM do
    let mut cases : Array Term := #[]
    let mut skipped : Array Term := #[]
    for (decl, text) in entries do
      let m ← match Manifest.parse text with
        | .ok m => pure m
        | .error e => throwError "verified_extern_difftest_main: the manifest of `{decl}`: {e}"
      -- A `@[csimp]` replacement (`attribute [local csimp]` included) would compile the binding's
      -- calls to other code, so the case would not call the symbol.
      if let some e := (Compiler.CSimp.ext.getState env).map.find? decl then
        throwError "verified_extern_difftest_main: the `@[csimp]` lemma `{e.thmName}` replaces \
          `{decl}`, so its calls would not reach its symbol"
      match ← caseFor decl m.prototype with
      | .ok c => cases := cases.push c
      | .error why => skipped := skipped.push (← `(($(quote decl.toString), $(quote why))))
    let body ← `(VerifiedExtern.Difftest.runAll #[$cases,*] #[$skipped,*])
    let type := mkApp (mkConst ``IO) (mkConst ``UInt32)
    let e ← elabTermEnsuringType body type
    synthesizeSyntheticMVarsNoPostponing
    let e ← instantiateMVars e
    if e.hasMVar then throwError "verified_extern_difftest_main: the harness has metavariables"
    let d : DefinitionVal :=
      { name := Name.mkSimple "main", levelParams := [], type := type, value := e
        hints := .opaque, safety := .safe }
    addAndCompile (.defnDecl d)

end VerifiedExtern.DifftestGen
