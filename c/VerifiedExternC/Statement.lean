/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import StandIn.LeanFFI
public import Lean.Meta.Basic
public import VerifiedExtern.Signature
public import VerifiedExtern.Manifest

/-!
# Reading a C backend statement

`LeanFFI.LeanCImplements units sym f`, decoded the same way by the backend
(`VerifiedExternC.Backend`, in the attribute) and by its validator (`cValidator`, in the reader,
against the final environment):

- `units` is a list literal of constants, each a **C unit**: a definition whose value is
  literally `CUnit.mk "file" "source" b`, with `b` the constant `false` (what
  `include_c "file"` writes) or `true` (what `inline_c "source"` writes, with an empty file), so
  the bytes compiled are the bytes the statement is about. Milestone 1 allows exactly one unit
  (PLAN.md, *The `verified_extern.o` facet*: one per module).
- `sym` reduces to a string literal.
-/

open Lean Meta VerifiedExtern

public section

namespace VerifiedExternC

/-- A C unit, as the statement names it: its constant and its recorded fields. -/
structure UnitRecord where
  const : Name
  file : String
  source : String
  /-- Written by `inline_c`: there is no file to compare the source with. -/
  inline : Bool

/-- The statement's parts. -/
structure Statement where
  units : Array UnitRecord
  symbol : String
  /-- The Lean function the statement is about. -/
  fn : Expr

/-- The source hash recorded in the manifest. STAND-IN for the frontend's AST hash: Lean's string
hash of the C unit's bytes, in hexadecimal. -/
def sourceHash (source : String) : String :=
  String.ofList (Nat.toDigits 16 (hash source).toNat)

/-- The elements of a list literal `[a, b, …]` (`List.cons a (List.cons b … List.nil)`). -/
partial def listElems (e : Expr) : MetaM (Array Expr) := do
  let e := e.consumeMData
  if e.isAppOfArity ``List.nil 1 then return #[]
  if e.isAppOfArity ``List.cons 3 then
    return #[e.appFn!.appArg!] ++ (← listElems e.appArg!)
  throwError "the units must be a list literal, `[u]`, but they are{indentExpr e}"

/-- The C unit `c`. -/
def unitRecord (c : Name) : MetaM UnitRecord := do
  let some (.defnInfo d) := (← getEnv).find? c
    | throwError "the unit `{c}` must be a definition by `include_c` or `inline_c`"
  match d.value.consumeMData.getAppFn, d.value.consumeMData.getAppArgs with
  | .const ``LeanCFrontend.CUnit.mk _, #[.lit (.strVal file), .lit (.strVal source), .const b _] =>
    if b == ``Bool.false then return { const := c, file, source, inline := false }
    if b == ``Bool.true && file.isEmpty then return { const := c, file, source, inline := true }
    throwError "the unit `{c}` must be defined by `include_c \"…\"` or `inline_c \"…\"`, \
      literally, but its value is{indentExpr d.value}"
  | _, _ => throwError "the unit `{c}` must be defined by `include_c \"…\"` or `inline_c \"…\"`, \
      literally, but its value is{indentExpr d.value}"

/-- Decode `LeanCImplements units sym f`. -/
def Statement.decode (stmt : Expr) : MetaM Statement := do
  unless stmt.isAppOfArity ``LeanFFI.LeanCImplements 4 do
    throwError "the statement is not `LeanCImplements units sym f`"
  let args := stmt.getAppArgs
  let mut units := #[]
  for u in ← listElems args[1]! do
    let .const c _ := u.consumeMData
      | throwError "each unit must be a constant defined by `include_c` or `inline_c`, but one \
          is{indentExpr u}"
    units := units.push (← unitRecord c)
  unless units.size == 1 do
    throwError "the statement names {units.size} units; milestone 1 allows exactly one"
  let .lit (.strVal symbol) ← whnf args[2]!
    | throwError "the symbol must be a string literal, but it is{indentExpr args[2]!}"
  return { units, symbol, fn := args[3]! }

/-- Milestone 1's units are declared in the binding's own module: the facet resolves a unit's file,
and an inline unit's quoted includes, relative to that module's directory (decision 10). The
check, for the declaration `decl` in `env`: a unit declared in another module, if any. -/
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
`nameToJson`), files, whether each is inline (`inline_c`), and source hashes. -/
def Statement.fields (s : Statement) : List (String × Json) :=
  [("units", Json.arr (s.units.map (nameToJson ·.const))),
   ("files", Json.arr (s.units.map (Json.str ·.file))),
   ("inline", Json.arr (s.units.map (Json.bool ·.inline))),
   ("sourceHashes", Json.arr (s.units.map (Json.str <| sourceHash ·.source)))]

end VerifiedExternC
