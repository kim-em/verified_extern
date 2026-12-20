/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import Lean.Meta.Basic
public import VerifiedExtern.Signature
public import VerifiedExtern.Manifest

/-!
# Reading a C backend statement

`LeanFFI.LeanCImplements units sym (LeanFFI.LeanFnSpec.of sig f)`, or
`LeanFFI.LeanCImplementsFrom Inv units sym (LeanFFI.LeanFnSpec.of sig f)`, the shapes of
lean-ffi-proofs decision 18 (a), decoded the same way by the backend (`VerifiedExternC.Backend`, in the
attribute), by its validator (`cValidator`, in the reader, against the final environment) and by
the replay (`verified_extern_c_replay`, against the replayed environment):

- `LeanCImplements` has exactly its three explicit arguments: `units` (index 0), `sym` (1) and
  `spec` (2). `LeanCImplementsFrom` has exactly its four: the invariant `Inv` (index 0), then
  `units`, `sym` and `spec`. `Inv` is any term of its type, a constant or an application (lvcc
  #799's `ConsBelowFn L`): the decoder keeps it and constrains it no further. A `From` binding's
  guarantee covers only calls where `Inv` holds in every memory the call's environment operations
  can produce (`StandIn.LeanFFI`), which its user assumes.
- `units` is a list literal of constants, each a **C unit**: a definition of type
  `LeanCFrontend.Embed.Included` whose value is literally what lean-c-frontend's `include_c "f.c"
  using "M.json"` or `inline_c ⸨c| … ⸩ using "M.json"` writes (the freeze, `Embed.freezeLit`): a
  chain of `let`s, one per distinct C type, around `Included.mk elaborated record manifestPath
  source`, whose `record` is the literal `Pinned.Record.mk manifest main predefines events`
  (`predefines`, the digest of the manifest's predefined-macro set, since lean-c-frontend #284),
  `manifestPath` a string literal and `source` a byte array literal, none referring to the `let`s.
  So the bytes the
  facet compiles (`source`) and the record that pins every file they read are those of the value
  the statement is about. Milestone 1 allows exactly one unit (PLAN.md, *The `verified_extern.o`
  facet*: one per module).
- `sym` reduces to a string literal.
- `spec` is syntactically `LeanFnSpec.of sig f` (its two arguments; nothing is unfolded), where
  `sig` is a literal signature, `LeanSig.mk [LeanTy.x, …] LeanTy.y` (as `⟨[.x, …], .y⟩`
  elaborates). `f` is read as it stands; the backend and the validator check that it is the
  declaration and that `sig` is the declaration's Lean type (`Statement.checkDecl`).

**The module system.** This file is a `module`, and neither lean-c-frontend's files nor
lean-ffi-proofs' (today, the stand-in `StandIn.LeanFFI`) are, so it cannot import them: it names
their constants (`includedMk`, `recordMk`, `implementsName`, `implementsFromName`, `fnSpecOf`, `sigMk`, `leanTys`)
without importing them, and reads the literals' shape only. Everything that needs the frontend's
code (the manifest, the expected record, the replay against the disk) is in the C backend's tools
(`VerifiedExternCTools.Units`), which are not modules and import it.
-/

open Lean Meta VerifiedExtern

public section

namespace VerifiedExternC

/-- `LeanCFrontend.Embed.Included`, the type of a C unit (named, not imported: see above). -/
def includedType : Name := `LeanCFrontend.Embed.Included

/-- Its constructor. -/
def includedMk : Name := `LeanCFrontend.Embed.Included.mk

/-- `LeanCFrontend.Pinned.Record.mk`. -/
def recordMk : Name := `LeanCFrontend.Pinned.Record.mk

/-- `LeanFFI.LeanCImplements`, the statement's head (named, not imported: see above). -/
def implementsName : Name := `LeanFFI.LeanCImplements

/-- `LeanFFI.LeanCImplementsFrom`, the head relative to an invariant. -/
def implementsFromName : Name := `LeanFFI.LeanCImplementsFrom

/-- `LeanFFI.LeanFnSpec.of`. -/
def fnSpecOf : Name := `LeanFFI.LeanFnSpec.of

/-- `LeanFFI.LeanSig.mk`. -/
def sigMk : Name := `LeanFFI.LeanSig.mk

/-- The constructors of `LeanFFI.LeanTy`, each with the Lean type it stands for (`LeanTy.type`). -/
def leanTys : List (Name × Name) :=
  [(`LeanFFI.LeanTy.uint8, ``UInt8), (`LeanFFI.LeanTy.uint16, ``UInt16),
   (`LeanFFI.LeanTy.uint32, ``UInt32), (`LeanFFI.LeanTy.uint64, ``UInt64),
   (`LeanFFI.LeanTy.usize, ``USize), (`LeanFFI.LeanTy.bool, ``Bool),
   (`LeanFFI.LeanTy.float, ``Float)]

/-- A C unit, as the statement names it: its constant and the parts of its literal the backend
reads. -/
structure UnitRecord where
  const : Name
  /-- `Included.manifestPath`: the manifest's path relative to the root of the Lake package of the
  unit's Lean file. -/
  manifestPath : String
  /-- `record.manifest`: the SHA-256 of the manifest's canonical form. -/
  manifestDigest : String
  /-- `record.main`: the unit's logical name (`src/f.c`, or `src/M.unit.c` for `inline_c`). -/
  main : String
  /-- The record's literal (`Pinned.Record.mk …`), which the facet's tool compares with the
  expected record checked in beside the manifest. -/
  record : Expr
  /-- `Included.source`: the bytes the frontend elaborated. -/
  source : ByteArray

/-- The unit's identity hash, which the manifest, the facet's record, the image check and the replay
compare: Lean's hash of the manifest's path, of the record's literal (`Expr.hash`, structural) and
of the source bytes, in hexadecimal. It identifies the unit across those steps, as the stand-in's
string hash did; the bytes compiled are checked against the record's SHA-256 digests by the
facet itself. -/
def UnitRecord.hash (u : UnitRecord) : String :=
  let h := mixHash (Hashable.hash u.manifestPath) (mixHash u.record.hash (Hashable.hash u.source))
  String.ofList (Nat.toDigits 16 h.toNat)

/-- The statement's parts. -/
structure Statement where
  units : Array UnitRecord
  symbol : String
  /-- `Inv` of `LeanCImplementsFrom Inv …`, as it stands; `none` for `LeanCImplements`. -/
  inv? : Option Expr
  /-- The Lean types of the signature's arguments (`sig.args`, by `LeanTy.type`). -/
  args : Array Name
  /-- The Lean type of its result (`sig.res`). -/
  res : Name
  /-- The Lean function the statement is about: `f` of `LeanFnSpec.of sig f`, as it stands. -/
  fn : Expr

/-- The elements of a list literal `[a, b, …]` (`List.cons a (List.cons b … List.nil)`). -/
partial def listElems (what : String) (e : Expr) : MetaM (Array Expr) := do
  let e := e.consumeMData
  if e.isAppOfArity ``List.nil 1 then return #[]
  if e.isAppOfArity ``List.cons 3 then
    return #[e.appFn!.appArg!] ++ (← listElems what e.appArg!)
  throwError "{what} must be a list literal, but they are{indentExpr e}"

/-- The body of a chain of `let`s (the freeze's types). -/
partial def letBody (e : Expr) : Expr :=
  match e.consumeMData with
  | .letE _ _ _ b _ => letBody b
  | e => e

/-- The C unit `c`. -/
def unitRecord (c : Name) : MetaM UnitRecord := do
  let some (.defnInfo d) := (← getEnv).find? c
    | throwError "the unit `{c}` must be a definition by `include_c` or `inline_c`"
  let bad {α} : MetaM α := throwError "the unit `{c}` must be defined by `include_c \"…\" using \"…\"` \
    or `inline_c … using \"…\"`, literally, but its value is{indentExpr d.value}"
  unless d.type.consumeMData == mkConst includedType do bad
  let body := letBody d.value
  unless body.isAppOfArity includedMk 4 do bad
  let args := body.getAppArgs
  let record := args[1]!.consumeMData
  let (.lit (.strVal manifestPath), .lit (.byteArrayVal source)) :=
      (args[2]!.consumeMData, args[3]!.consumeMData) | bad
  unless record.isAppOfArity recordMk 4 && !record.hasLooseBVars do bad
  let (.lit (.strVal manifestDigest), .lit (.strVal main)) :=
      (record.getArg! 0 |>.consumeMData, record.getArg! 1 |>.consumeMData) | bad
  return { const := c, manifestPath, manifestDigest, main, record, source }

/-- The Lean type of a literal `LeanTy` constructor (`what` names it in errors). -/
def leanTy (what : String) (e : Expr) : MetaM Name := do
  if let .const c [] := e.consumeMData then
    if let some (_, ty) := leanTys.find? (·.1 == c) then return ty
  throwError "{what} must be a `LeanFFI.LeanTy` constructor, literally (`.uint64`, …), but it \
    is{indentExpr e}"

/-- Decode `LeanCImplements units sym (LeanFnSpec.of sig f)` or
`LeanCImplementsFrom Inv units sym (LeanFnSpec.of sig f)`. -/
def Statement.decode (stmt : Expr) : MetaM Statement := do
  let (inv?, args) ←
    if stmt.isAppOfArity implementsName 3 then pure (none, stmt.getAppArgs)
    else if stmt.isAppOfArity implementsFromName 4 then
      let all := stmt.getAppArgs
      pure (some all[0]!, all.extract 1 4)
    else throwError "the statement is neither `{implementsName} units sym spec`, with its three \
      arguments, nor `{implementsFromName} Inv units sym spec`, with its four, but{indentExpr stmt}"
  let mut units := #[]
  for u in ← listElems "the units" args[0]! do
    let .const c _ := u.consumeMData
      | throwError "each unit must be a constant defined by `include_c` or `inline_c`, but one \
          is{indentExpr u}"
    units := units.push (← unitRecord c)
  unless units.size == 1 do
    throwError "the statement names {units.size} units; milestone 1 allows exactly one"
  let .lit (.strVal symbol) ← whnf args[1]!
    | throwError "the symbol must be a string literal, but it is{indentExpr args[1]!}"
  let spec := args[2]!.consumeMData
  unless spec.isAppOfArity fnSpecOf 2 do
    throwError "the spec must be `{fnSpecOf} sig f`, literally, but it is{indentExpr spec}"
  let sig := spec.getArg! 0 |>.consumeMData
  unless sig.isAppOfArity sigMk 2 do
    throwError "the signature must be a literal `{sigMk} [args] res` (`⟨[.uint64], .uint64⟩`), \
      but it is{indentExpr sig}"
  let argTys ← (← listElems "the signature's arguments" (sig.getArg! 0)).mapM
    (leanTy "each argument of the signature")
  let res ← leanTy "the signature's result" (sig.getArg! 1)
  return { units, symbol, inv?, args := argTys, res, fn := spec.getArg! 1 }

/-- The Lean type the signature describes (`LeanSig.Fn sig`). -/
def Statement.sigType (s : Statement) : Expr :=
  s.args.foldr (fun a b => .forallE `x (mkConst a) b .default) (mkConst s.res)

/-- The checks of the statement against the declaration `decl` (in the backend and the
validator), as an error message if one fails: the signature `sig` is `decl`'s Lean type, and `f`
is `decl`, both up to definitional equality at transparency `.all`. That is the transparency at
which the compiler reads a type for its IR signature (`toLCNFType`'s `whnfEta`), so a type alias
(`def Word := UInt64`; also an irreducible one, though `LeanFnSpec.of` then needs `f` unfolded
to elaborate) is accepted exactly when the compiler sees through it
to the same scalar (`Accept.Alias`). A structure wrapper is not an alias: the compiler represents
a one-field structure by its field, but it is not definitionally the scalar, so no `LeanSig`
describes it (`Reject.StructWrapper`). -/
def Statement.checkDecl (s : Statement) (decl : Name) : MetaM (Option MessageData) := do
  let declTy := (← getConstInfo decl).type
  unless ← withTransparency .all <| isDefEq s.sigType declTy do
    return some m!"the spec's signature describes{indentExpr s.sigType}\nbut `{decl}` has the \
      type{indentExpr declTy}"
  unless ← withTransparency .all <| isDefEq s.fn (mkConst decl) do
    return some m!"the statement is about{indentExpr s.fn}\nnot `{decl}`"
  return none

/-- Milestone 1's units are declared in the binding's own module: the facet finds a unit's manifest
from that module's Lake package (decision 10). The check, for the declaration `decl` in `env`: a unit declared in another module, if any. -/
def Statement.foreignUnit? (s : Statement) (env : Environment) (decl : Name) : Option Name :=
  (s.units.find? fun u => env.getModuleIdxFor? u.const != env.getModuleIdxFor? decl).map (·.const)

/-- The symbols of the C backend start with this (`Hygiene.verifiedPrefixes`). -/
def symbolPrefix : String := "vx_"

/-- Milestone 1's signatures: every parameter and the result scalar. -/
def scalarOnly (sig : Sig) : Except String Unit := do
  for h : i in [0:sig.params.size] do
    unless sig.params[i].own == .scalar do
      throw s!"parameter {i + 1} is `{sig.params[i].own}`; the C backend takes scalar signatures \
        only until milestones 2–4"
  unless sig.resultOwn == .scalar do
    throw s!"the result is `{sig.resultOwn}`; the C backend takes scalar signatures only until \
      milestone 3"

/-- The manifest fields of the units: their constants (in core's lossless name encoding,
`nameToJson`), logical names (`record.main`), manifests (`manifestPath`) and identity hashes
(`UnitRecord.hash`, under the stand-in's key `sourceHashes`). -/
def Statement.fields (s : Statement) : List (String × Json) :=
  [("units", Json.arr (s.units.map (nameToJson ·.const))),
   ("files", Json.arr (s.units.map (Json.str ·.main))),
   ("manifests", Json.arr (s.units.map (Json.str ·.manifestPath))),
   ("sourceHashes", Json.arr (s.units.map (Json.str ·.hash)))]

end VerifiedExternC
