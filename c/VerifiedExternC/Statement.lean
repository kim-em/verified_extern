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

**The module system.** This file is a `module`, and lean-c-frontend's are not, so it cannot import
them: it names the frontend's constants (`includedMk`, `recordMk`) without importing them, and reads
the literal's shape only. Everything that needs the frontend's code (the manifest, the expected
record, the replay against the disk) is in the C backend's tools (`VerifiedExternCTools.Units`),
which are not modules and import it.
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
  /-- The Lean function the statement is about. -/
  fn : Expr

/-- The elements of a list literal `[a, b, …]` (`List.cons a (List.cons b … List.nil)`). -/
partial def listElems (e : Expr) : MetaM (Array Expr) := do
  let e := e.consumeMData
  if e.isAppOfArity ``List.nil 1 then return #[]
  if e.isAppOfArity ``List.cons 3 then
    return #[e.appFn!.appArg!] ++ (← listElems e.appArg!)
  throwError "the units must be a list literal, `[u]`, but they are{indentExpr e}"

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

/-- Decode `LeanCImplements units sym f`. -/
def Statement.decode (stmt : Expr) : MetaM Statement := do
  unless stmt.isAppOfArity ``LeanFFI.LeanCImplements 5 do
    throwError "the statement is not `LeanCImplements units sym f`"
  let args := stmt.getAppArgs
  unless args[1]!.consumeMData == mkConst includedType do
    throwError "the units must be a list of `{includedType}`, but their type is{indentExpr args[1]!}"
  let mut units := #[]
  for u in ← listElems args[2]! do
    let .const c _ := u.consumeMData
      | throwError "each unit must be a constant defined by `include_c` or `inline_c`, but one \
          is{indentExpr u}"
    units := units.push (← unitRecord c)
  unless units.size == 1 do
    throwError "the statement names {units.size} units; milestone 1 allows exactly one"
  let .lit (.strVal symbol) ← whnf args[3]!
    | throwError "the symbol must be a string literal, but it is{indentExpr args[3]!}"
  return { units, symbol, fn := args[4]! }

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
