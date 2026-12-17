/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern
public meta import VerifiedExtern
public meta import Lean.Meta.Basic

/-!
# A backend for testing the shared checks

`TestImpl sym own res f` has no content (it is `True`). Its backend reads the symbol, the stated
ownership list (comma-separated) and result class from string literals, and checks that `f` is the
declaration. It exists only in the tests, to exercise the attribute's own checks; no library
module registers it.
-/

open Lean Meta VerifiedExtern

public section

namespace VerifiedExternTests

/-- A statement with no content, for tests. -/
@[expose] def TestImpl {α : Sort _} (_sym _own _res : String) (_f : α) : Prop := True

meta def strLit (e : Expr) : MetaM String := do
  match (← whnf e) with
  | .lit (.strVal s) => return s
  | e => throwError "test backend: expected a string literal, got{indentExpr e}"

meta def testBackend : Backend where
  id := `VerifiedExternTests.test
  name := "test"
  head := ``TestImpl
  module := `VerifiedExternTests.TestBackend
  token := ""
  symbolPrefix := "vx_"
  compilers := [`clang, `lvcc]
  check req := do
    let args := req.stmt.getAppArgs
    let sym ← strLit args[1]!
    let own ← strLit args[2]!
    let res ← strLit args[3]!
    unless ← withTransparency .all <| isDefEq args[4]! (mkConst req.decl) do
      throwError "test backend: the statement is not about `{req.decl}`"
    let own? := if own == "-" then none else some <|
      ((own.splitOn ",").filterMap Own.ofString?).toArray
    -- A choice of compiler, as the C backend has: `clang` (the default) or `lvcc`.
    let compiler := req.compiler?.getD `clang
    unless [`clang, `lvcc].contains compiler do
      throwError "test backend: unknown compiler `{compiler}`"
    return { symbol := sym, own?, resultOwn? := Own.ofString? res, compiler? := some compiler,
             fields := [("test", Json.str "yes")] }

verified_extern_backend VerifiedExternTests.test for VerifiedExternTests.TestImpl

/-- A statement with no content, for a backend with no choice of compiler (as assembly has). -/
@[expose] def TestFixed {α : Sort _} (_sym : String) (_f : α) : Prop := True

meta def fixedBackend : Backend where
  id := `VerifiedExternTests.fixed
  name := "fixed"
  head := ``TestFixed
  module := `VerifiedExternTests.TestBackend
  token := ""
  symbolPrefix := "vx_"
  check req := do
    if let some c := req.compiler? then throwError "fixed backend: asked for the compiler `{c}`"
    return { symbol := ← strLit req.stmt.getAppArgs[1]! }

verified_extern_backend VerifiedExternTests.fixed for VerifiedExternTests.TestFixed

meta initialize registerBackend { testBackend with token := VerifiedExternTests.test.registrationToken }
meta initialize registerBackend { fixedBackend with token := VerifiedExternTests.fixed.registrationToken }

end VerifiedExternTests
