/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Common

/-!
# `verified_extern_c_units <module> <out.json>`: the frozen units a module binds

Run by the `verified_extern.o` facet. It imports the module and writes, for each C binding whose
manifest the module itself holds, the symbol, the C prototype (which the reader checks against
EmitC's) and the frozen unit's constant, file and source (the literal, so the facet compiles the
bytes the statement is about). It checks nothing else: the reader does.
-/

open Lean VerifiedExtern VerifiedExtern.Reader VerifiedExtern.C

def main (args : List String) : IO UInt32 := do
  let [modS, out] := args
    | IO.eprintln "usage: verified_extern_c_units <module> <out.json>"; return 2
  let mod := modS.toName
  initSearchPath (← findSysroot)
  let env ← importModules #[{ module := mod }] {}
  let some idx := env.getModuleIdx? mod
    | IO.eprintln s!"verified_extern_c_units: `{mod}` is not loaded"; return 1
  let mut recs := #[]
  for n in env.header.moduleData[idx.toNat]!.constNames do
    unless (match n with | .str _ s => s == manifestSuffix | _ => false) do continue
    let some text := manifestText? env n
      | IO.eprintln s!"verified_extern_c_units: `{n}` is not a string literal"; return 1
    let m ← match Manifest.parse text with
      | .ok m => pure m
      | .error e => IO.eprintln s!"verified_extern_c_units: `{n}`: {e}"; return 1
    unless m.backend == backendId do continue
    let units ← match manifestUnits m with
      | .ok us => pure us
      | .error e => IO.eprintln s!"verified_extern_c_units: {e}"; return 1
    let mut us := #[]
    for u in units do
      match ← (runMeta env (frozenUnit u) |>.toBaseIO) with
      | .ok c => us := us.push (Json.mkObj [("const", u.toString), ("file", c.file),
          ("source", c.source)])
      | .error e => IO.eprintln s!"verified_extern_c_units: `{m.decl}`: {← e.toMessageData.toString}"; return 1
    recs := recs.push <| Json.mkObj [("decl", m.decl.toString), ("symbol", m.symbol),
      ("cPrototype", m.cPrototype), ("units", Json.arr us)]
  IO.FS.writeFile out ((Json.arr recs).compress ++ "\n")
  return 0
