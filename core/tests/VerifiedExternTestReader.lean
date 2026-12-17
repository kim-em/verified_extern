/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTools.Reader

/-!
# `verified_extern_read_test`: the reader with the test backend's validator

The validator re-derives the binding from the spec's statement `TestImpl sym own res f`, as a real
backend's validator does from its own statement: the statement's head, its symbol, ownership list
and result class against the manifest, and `f` definitionally equal to the declaration.
-/

open Lean Meta VerifiedExtern VerifiedExtern.Reader

def testValidator : Validator where
  id := `VerifiedExternTests.test
  symbolPrefix := "vx_"
  check env m stmt _ := do
    unless stmt.isAppOfArity `VerifiedExternTests.TestImpl 5 do
      throw s!"the spec `{m.spec}` of `{m.decl}` does not state `TestImpl`"
    let args := stmt.getAppArgs
    -- The same decoding as the test backend's (`TestBackend.strLit`): the argument's `whnf`.
    let str (e : Expr) : ExceptT String IO String := do
      match ← (runMeta env (whnf e) : IO _) with
      | .lit (.strVal s) => pure s
      | _ => throw s!"the spec `{m.spec}` of `{m.decl}` has an argument that is not a string"
    let sym ← str args[1]!
    unless sym == m.symbol do
      throw s!"the spec `{m.spec}` states the symbol `{sym}`, but the manifest of `{m.decl}` records \
        `{m.symbol}`"
    let own ← str args[2]!
    unless own == "-" || own == ",".intercalate (m.signature.own.toList.map (·.toString)) do
      throw s!"the spec `{m.spec}` states the ownership list `{own}`, but the manifest of \
        `{m.decl}` records {m.signature.own.toList.map (·.toString)}"
    let res ← str args[3]!
    unless res == "-" || res == m.signature.resultOwn.toString do
      throw s!"the spec `{m.spec}` states a `{res}` result, but the manifest of `{m.decl}` records \
        `{m.signature.resultOwn}`"
    let ok ← (runMeta env (withTransparency .all <| isDefEq args[4]! (mkConst m.decl)) : IO _)
    unless ok do throw s!"the spec `{m.spec}` is not about `{m.decl}`"

/-- The fixed backend's (`TestFixed sym f`): the symbol and the declaration. -/
def fixedValidator : Validator where
  id := `VerifiedExternTests.fixed
  symbolPrefix := "vx_"
  check env m stmt _ := do
    unless stmt.isAppOfArity `VerifiedExternTests.TestFixed 3 do
      throw s!"the spec `{m.spec}` of `{m.decl}` does not state `TestFixed`"
    let args := stmt.getAppArgs
    match ← (runMeta env (whnf args[1]!) : IO _) with
    | .lit (.strVal s) =>
      unless s == m.symbol do throw s!"the spec `{m.spec}` states the symbol `{s}`"
    | _ => throw s!"the spec `{m.spec}` of `{m.decl}` has an argument that is not a string"
    unless m.compiler.isNone do throw s!"`{m.decl}` records a compiler for a fixed backend"
    let ok ← (runMeta env (withTransparency .all <| isDefEq args[2]! (mkConst m.decl)) : IO _)
    unless ok do throw s!"the spec `{m.spec}` is not about `{m.decl}`"

def main (args : List String) : IO UInt32 :=
  VerifiedExtern.Reader.main [testValidator, fixedValidator] args
