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

The file must not be a `module`; every binding and prototype must be imported; and no compiler
override may replace one.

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

/-- `whnf` unfolding every definition. -/
meta def whnfAll (e : Expr) : MetaM Expr := withTransparency .all (whnf e)

/-- The constant `VerifiedExtern.Difftest.<pre><T>` for the scalar type `t`, as a pre-resolved
identifier, so that a namesake in the harness file's namespaces cannot capture it. -/
meta def scalarInst (pre : String) (t : Expr) : Ident :=
  match t.consumeMData with
  | .const n _ => mkCIdent (`VerifiedExtern.Difftest ++ .mkSimple (pre ++ n.toString))
  | _ => mkCIdent (`VerifiedExtern.Difftest ++ .mkSimple pre)

/-- The case for `decl` with prototype `proto`, or why it is skipped. Parameter and result types
are compared after unfolding definitions (`whnfAll`), so an alias of a scalar type is a scalar. -/
meta def caseFor (decl proto : Name) : TermElabM (Except String Term) := do
  let info ← getConstInfo decl
  unless info.levelParams.isEmpty do return .error "it is universe polymorphic"
  -- At `.all` transparency, so that an irreducible alias of a function type is looked through.
  withTransparency .all <| forallTelescopeReducing info.type fun xs r => do
    let mut tys := #[]
    for x in xs do
      let t ← whnfAll (← inferType x)
      unless isScalar t do
        return .error s!"the parameter type `{← ppExpr t}` is not a scalar"
      tys := tys.push t
    let r ← whnfAll r
    unless isScalar r do return .error s!"the result type `{← ppExpr r}` is not a scalar"
    -- Both sides as functions of the reduced types, so that the generated code type-checks
    -- however the binding spells them (an irreducible alias included).
    -- The constant is cast to the reduced function type first, so that every later step (the
    -- compiler's included) sees an application of a function type.
    let asScalars (c : Name) : MetaM Expr :=
      withLocalDeclsDND (tys.mapIdx fun i t => (.mkSimple s!"y{i}", t)) fun ys => do
        let fnTy ← mkForallFVars ys r
        mkLambdaFVars ys (mkAppN (← mkExpectedTypeHint (mkConst c) fnTy) ys)
    let f ← exprToSyntax (← asScalars decl)
    let p ← exprToSyntax (← asScalars proto)
    let xs : Array Ident := (Array.range tys.size).map fun i => mkIdent (.mkSimple s!"x{i}")
    let tyStx ← tys.mapM exprToSyntax
    let rStx ← exprToSyntax r
    -- Raw literals, which the harness file's `OfNat` instances cannot reinterpret.
    let lit (n : Nat) : TermElabM Term := exprToSyntax (mkRawNatLit n)
    let reprs ← xs.mapM fun x => `(VerifiedExtern.Difftest.Shown.shown $x)
    let counts ← (tys.zip tyStx).mapM fun (t, ts) =>
      `((@VerifiedExtern.Difftest.Sample.edges $ts $(scalarInst "sample" t)).size)
    let same := scalarInst "same" r
    let mut body : Term ←
      `((@VerifiedExtern.Difftest.compare $rStx $same _ [$reprs,*] ($f $xs*) ($p $xs*), g))
    for i in (List.range tys.size).reverse do
      let k ← `(ks.getD $(← lit i) $(← lit 0))
      let pick ← `(@VerifiedExtern.Difftest.Sample.pickAt $(tyStx[i]!) $(scalarInst "sample" tys[i]!))
      body ← `(let ($(xs[i]!), g) := $pick $k g; $body)
    let counts ← `(#[$counts,*])
    let run ← `(fun ks g => $body)
    return .ok (← `(VerifiedExtern.Difftest.Case.mk $(quote decl.toString) $counts $run))

/-- A compiler override of the binding `n` (an extern, so not counting that). -/
meta def bindingOverride? (env : Environment) (n : Name) : Option MessageData :=
  if let some q := Compiler.getImplementedBy? env n then some m!"`@[implemented_by {q}]`"
  else if let some e := (Compiler.CSimp.ext.getState env).map.find? n then
    some m!"the `@[csimp]` lemma `{e.thmName}`"
  else if Compiler.hasMacroInlineAttribute env n then some m!"`@[macro_inline]`"
  else none

/-- A compiler override of the prototype `n`. -/
meta def prototypeOverride? (env : Environment) (n : Name) : Option MessageData :=
  if let some o := VerifiedExtern.overrideOf? env n then some o
  else if Compiler.hasMacroInlineAttribute env n then some m!"`@[macro_inline]`"
  else none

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
      -- EmitC resolves externs in the file's final environment: a binding or prototype declared
      -- in this file could still gain an `@[extern]` (or another override) after this command.
      -- Imported ones cannot, as those attributes apply only in the declaring module.
      for (what, n) in [("binding", decl), ("prototype", m.prototype)] do
        if (env.getModuleIdxFor? n).isNone then
          throwError "verified_extern_difftest_main: the {what} `{n}` is declared in this file, \
            where a later attribute could change what its calls run; declare it in an imported \
            module"
      -- A compiler override of either side, added after the attribute's checks (`attribute
      -- [local csimp]` included), would compile its calls to other code: the binding's might not
      -- reach its symbol, or the prototype's might reach it too.
      if let some why := bindingOverride? env decl then
        throwError "verified_extern_difftest_main: {why} replaces the binding `{decl}`, so its \
          calls would not reach its symbol"
      if let some why := prototypeOverride? env m.prototype then
        throwError "verified_extern_difftest_main: {why} replaces the prototype `{m.prototype}`, \
          so its calls would not run its definition"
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
