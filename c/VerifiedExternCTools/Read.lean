/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Common

/-!
# `verified_extern_c_read`: the reader with the C backend's validator

The validator re-derives the binding from the spec's statement in the final environment
(`Statement.decode`, as the backend does in the attribute) and compares it with the manifest: the
symbol, the units with their files and source hashes, the declaration, the scalar signature and
the compiler (`clang`).
-/

open Lean Meta VerifiedExtern VerifiedExtern.Reader VerifiedExtern.C

def cValidator : Validator where
  id := backendId
  symbolPrefix := VerifiedExtern.C.symbolPrefix
  check env m stmt _ := do
    let s ← match ← (runMeta env (Statement.decode stmt) |>.toBaseIO) with
      | .ok s => pure s
      | .error e => throw s!"the spec `{m.spec}` of `{m.decl}`: {e}"
    unless s.symbol == m.symbol do
      throw s!"the spec `{m.spec}` states the symbol `{s.symbol}`, but the manifest of `{m.decl}` \
        records `{m.symbol}`"
    for (k, v) in s.fields do
      unless m.backendFields.lookup k == some v do
        throw s!"the spec `{m.spec}` gives the {k} {v.compress}, but the manifest of `{m.decl}` \
          records {(m.backendFields.lookup k).map (·.compress)}"
    if let .error e := scalarOnly m.signature then throw s!"`{m.decl}`: {e}"
    unless m.compiler == some `clang do
      throw s!"`{m.decl}` records the compiler {m.compiler}; the C backend builds with `clang` only"
    let ok ← (runMeta env (withTransparency .all <| isDefEq s.fn (mkConst m.decl)) : IO _)
    unless ok do throw s!"the spec `{m.spec}` is not about `{m.decl}`"

def main (args : List String) : IO UInt32 := VerifiedExtern.Reader.main [cValidator] args
