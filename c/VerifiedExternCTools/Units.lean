/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Common

/-!
# `verified_extern_c_units --setup <setup.json> <module> <out.json>`: a module's frozen units

Run by the `verified_extern.o` facet, after the reader (`verified_extern_c_read`) has accepted the
module. It imports the module from the exact artifacts Lake fetched (`--setup`, `importExact`), and
writes, for each C binding whose manifest the module itself holds, the symbol, the C prototype and
the frozen unit (its constant in core's name encoding, its file and its source: the literal, so the
facet compiles the bytes the statement is about). Each binding is first checked again here with the
reader's own check and the C validator (`checkOne`, `cValidator`), so that everything written comes
from a binding the reader accepts, in this very environment.
-/

open Lean VerifiedExtern VerifiedExtern.Reader VerifiedExternC

def main (args : List String) : IO UInt32 := do
  let ["--setup", setup, modS, out] := args
    | IO.eprintln "usage: verified_extern_c_units --setup <setup.json> <module> <out.json>"
      return 2
  let mod := modS.toName
  let sysroot ← findSysroot
  initSearchPath sysroot
  let arts ← loadSetupArts setup
  let env ← match ← (importExact #[mod] (some arts) (sysroot / "lib" / "lean")).run with
    | .ok env => pure env
    | .error e => IO.eprintln s!"verified_extern_c_units: {e}"; return 1
  let some idx := env.getModuleIdx? mod
    | IO.eprintln s!"verified_extern_c_units: `{mod}` is not loaded"; return 1
  let csimp := csimpEntries env
  let mut recs := #[]
  for n in env.header.moduleData[idx.toNat]!.constNames do
    unless (match n with | .str _ s => s == manifestSuffix | _ => false) do continue
    if let .error e ← (checkOne env csimp [cValidator] mod n).run then
      IO.eprintln s!"verified_extern_c_units: {mod}: {e}"; return 1
    let some (.defnInfo { value := .lit (.strVal text), .. }) := env.find? n
      | IO.eprintln s!"verified_extern_c_units: `{n}` is not a string literal"; return 1
    let m ← match Manifest.parse text with
      | .ok m => pure m
      | .error e => IO.eprintln s!"verified_extern_c_units: `{n}`: {e}"; return 1
    let units ← match manifestUnits m with
      | .ok us => pure us
      | .error e => IO.eprintln s!"verified_extern_c_units: {e}"; return 1
    let mut us := #[]
    for u in units do
      match ← (runMeta env (frozenUnit u) |>.toBaseIO) with
      | .ok c => us := us.push (Json.mkObj [("const", (nameToJson u).compress),
          ("name", u.toString), ("file", c.file), ("inline", c.inline),
          ("source", c.source)])
      | .error e => IO.eprintln s!"verified_extern_c_units: `{m.decl}`: {e}"; return 1
    recs := recs.push <| Json.mkObj [("decl", m.decl.toString), ("symbol", m.symbol),
      ("cPrototype", m.cPrototype), ("units", Json.arr us)]
  IO.FS.writeFile out ((Json.arr recs).compress ++ "\n")
  return 0
