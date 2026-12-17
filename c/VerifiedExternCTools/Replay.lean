/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Common
import Lean.Replay

/-!
# `verified_extern_c_replay --setup F --inventory F [--record F] MODULE`: the kernel replay

Run by `lake run verified_extern_replay --image EXE`, one process per module with C bindings in the
image's inventory, after the script has checked the digests of the image, its inventory, its setup
file and every artifact the setup names (PLAN.md, *Merged image check and replay*). For `MODULE`:

1. It imports `MODULE` from exactly the artifacts the setup file names (`importExact`: every other
   module must be the toolchain's own), without running any initializer.
2. The bindings are the inventory's: each must be a manifest of `MODULE` whose spec is the
   inventory's, and every manifest of `MODULE` must be in the inventory.
3. It builds a base environment of the toolchain's modules only (the modules of the import closure
   that are not in the setup file, imported from the sysroot alone), and collects the dependency
   closure of each binding: its spec, the declaration and its prototype, and the C unit constants
   (the constants used by types and values, plus each inductive's constructors and recursors). A
   closure constant in the base must be identical to the base's; every other one (the C backend's,
   the stand-ins', the examples') is checked again by the kernel, `Kernel.Environment.replay`, the
   replay of the toolchain's `leanchecker`.
4. On the replayed environment it walks each closure again, requires the axioms to be the standard
   three, the spec to be a theorem of the type hash the inventory records, whose statement, read as
   the attribute and the reader read it (the platform premise up to definitional equality,
   `Statement.decode`), is `LeanFFI.LeanCImplements` of the inventory's units and symbol, and each
   unit's source hash (the stand-in for the AST hash, recomputed from the replayed literal) to be
   the inventory's.
5. With `--record`, it writes the replay record.

What this removes is the trust that no declaration in a spec's closure skipped kernel checking (for
example under `debug.skipKernelTC` in an imported module).
-/

open Lean VerifiedExtern VerifiedExtern.Reader VerifiedExternC

namespace VerifiedExternC.Replay

/-- The constants a constant depends on: those of its type and value, and the members of its
inductive family. -/
def deps (ci : ConstantInfo) : List Name :=
  let used := ci.getUsedConstantsAsSet.toList
  match ci with
  | .inductInfo i => i.ctors ++ i.all ++ used
  | .ctorInfo c => c.induct :: used
  | .recInfo r => r.all ++ used
  | _ => used

/-- The dependency closure of `roots`, looked up with `find?`. -/
def closure (find? : Name → Option ConstantInfo) (roots : List Name) :
    Except String (Std.HashMap Name ConstantInfo) := do
  let mut todo := roots
  let mut seen : Std.HashMap Name ConstantInfo := {}
  while !todo.isEmpty do
    let n := todo.head!
    todo := todo.tail!
    if seen.contains n then continue
    let some ci := find? n | throw s!"unknown constant `{n}` in the closure of {roots}"
    seen := seen.insert n ci
    todo := deps ci ++ todo
  return seen

/-- An inventory entry. -/
structure Entry where
  decl : String
  symbol : String
  spec : String
  specTypeHash : String
  units : Array (String × String)

def readInventory (file : System.FilePath) (mod : String) : IO (Array Entry) := do
  let j ← IO.ofExcept <| Json.parse (← IO.FS.readFile file)
  let r : Except String (Array Entry) := do
    let rs ← j.getArr?
    rs.filterMapM fun r => do
      unless (← r.getObjValAs? String "module") == mod do return none
      let us ← (← r.getObjVal? "units").getArr?
      let units ← us.mapM fun u => return ((← u.getObjValAs? String "name" : String),
        (← u.getObjValAs? String "sourceHash" : String))
      let decl ← r.getObjValAs? String "decl"
      let symbol ← r.getObjValAs? String "symbol"
      let spec ← r.getObjValAs? String "spec"
      let specTypeHash ← r.getObjValAs? String "specTypeHash"
      return some ({ decl, symbol, spec, specTypeHash, units } : Entry)
  IO.ofExcept (r.mapError (s!"the inventory {file}: " ++ ·))

def usage : String :=
  "usage: verified_extern_c_replay --setup <setup.json> --inventory <inventory.json> \
    [--record <out.json>] <module>"

/-- The name whose `toString` is `s` among `names`. -/
def findName (names : Array Name) (s : String) : Option Name := names.find? (·.toString == s)

def run (setup inv : System.FilePath) (record? : Option System.FilePath) (modS : String) :
    ExceptT String IO Unit := do
  let sysroot ← findSysroot
  let libDir := sysroot / "lib" / "lean"
  initSearchPath sysroot
  let arts ← loadSetupArts setup
  let some mod := findName (arts.toArray.map (·.1)) modS
    | throw s!"`{modS}` is not a module of the setup file {setup}"
  -- 1. The target, from the exact artifacts.
  let target ← importExact #[mod] (some arts) libDir
  let some idx := target.getModuleIdx? mod | throw s!"`{mod}` is not loaded"
  -- 2. The bindings: the inventory's, and every manifest of the module.
  let entries ← readInventory inv modS
  if entries.isEmpty then throw s!"the inventory {inv} lists no binding of `{mod}`"
  let mut roots : Array Name := #[]
  let mut found : Array String := #[]
  for n in target.header.moduleData[idx.toNat]!.constNames do
    unless (match n with | .str _ s => s == manifestSuffix | _ => false) do continue
    let some (.defnInfo { value := .lit (.strVal text), .. }) := target.find? n
      | throw s!"`{n}` is not a string literal"
    let m ← match Manifest.parse text with
      | .ok m => pure m
      | .error e => throw s!"`{n}`: {e}"
    let some e := entries.find? (·.decl == m.decl.toString)
      | throw s!"`{mod}` binds `{m.decl}`, which the inventory {inv} does not list"
    unless e.spec == m.spec.toString && e.symbol == m.symbol do
      throw s!"the manifest of `{m.decl}` records the spec `{m.spec}` and the symbol `{m.symbol}`, \
        but the inventory records `{e.spec}` and `{e.symbol}`"
    found := found.push e.decl
    roots := roots ++ #[m.spec, m.decl, m.prototype] ++
      (← match manifestUnits m with | .ok us => pure us | .error e => throw e)
  for e in entries do
    unless found.contains e.decl do
      throw s!"the inventory lists `{e.decl}` in `{mod}`, which has no manifest for it"
  -- 3. The base: the toolchain's modules of the closure, from the sysroot alone.
  let toolchain := target.header.moduleNames.filter (!arts.contains ·)
  searchPathRef.set [libDir]
  let base ← importModules (toolchain.map ({ module := · })) {} (loadExts := false)
  let cl ← match closure target.find? roots.toList with
    | .ok cl => pure cl
    | .error e => throw e
  let mut newConstants : Std.HashMap Name ConstantInfo := {}
  for (n, ci) in cl do
    match base.find? n with
    | some ci' =>
      unless ci == ci' do
        throw s!"`{n}` in the closure differs from the toolchain's declaration of that name"
    | none => newConstants := newConstants.insert n ci
  let kenv ← match ← (base.toKernelEnv.replay newConstants).toBaseIO with
    | .ok k => pure k
    | .error e => throw s!"the kernel rejected a declaration in the closure of the bindings of \
        `{mod}`: {e}"
  -- 4. Axioms, statements and source hashes, on the replayed environment.
  let some kcl := (closure kenv.find? roots.toList).toOption
    | throw "the closure is incomplete in the replayed environment"
  for (n, ci) in kcl do
    if ci matches .axiomInfo _ then
      unless standardAxioms.contains n do
        throw s!"the closure of the bindings of `{mod}` depends on the axiom `{n}`"
  for e in entries do
    let some spec := findName (kcl.toArray.map (·.1)) e.spec | throw s!"`{e.spec}` is missing"
    let some (.thmInfo t) := kenv.find? spec
      | throw s!"the spec `{spec}` is not a theorem in the replayed environment"
    unless toString t.type.hash == e.specTypeHash do
      throw s!"the type of `{spec}` does not have the hash the inventory records"
    -- The statement, read as the attribute and the reader read it (`stripPlatformPremise`, up to
    -- definitional equality; `Statement.decode`, whose symbol is the `whnf` of the argument), in
    -- the replayed environment.
    let renv := Environment.ofKernelEnv kenv
    let decoded ← (runMeta renv do
        let (_, stmt) ← stripPlatformPremise t.type
        Statement.decode stmt).toBaseIO
    let st ← match decoded with
      | .ok st => pure st
      | .error err => throw s!"the spec `{spec}` does not state `LeanFFI.LeanCImplements` as the \
          C backend reads it: {err}"
    unless st.symbol == e.symbol do
      throw s!"the spec `{spec}` states the symbol `{st.symbol}`, not the inventory's `{e.symbol}`"
    unless st.units.map (·.const.toString) == e.units.map (·.1) do
      throw s!"the spec `{spec}` names the units {st.units.toList.map (·.const)}, not the \
        inventory's {e.units.toList.map (·.1)}"
    for (u, (_, h)) in st.units.zip e.units do
      unless sourceHash u.source == h do
        throw s!"the unit `{u.const}` has the source hash {sourceHash u.source}, but the inventory \
          records {h}"
  IO.println s!"verified_extern_replay: {mod}: {entries.size} binding(s), {newConstants.size} \
    constants replayed by the kernel against the toolchain ({cl.size} in the closure)"
  if let some file := record? then
    let rec_ := Json.mkObj [("schema", "verified_extern.c.replay-1"), ("module", modS),
      ("toolchain", Json.mkObj [("version", Lean.versionString), ("githash", Lean.githash)]),
      ("bindings", Json.arr <| entries.map fun e => Json.mkObj [("decl", e.decl),
        ("symbol", e.symbol), ("spec", e.spec), ("specTypeHash", e.specTypeHash)]),
      ("replayed", toJson newConstants.size), ("closure", toJson cl.size)]
    if let some d := file.parent then IO.FS.createDirAll d
    IO.FS.writeFile file (rec_.pretty ++ "\n")

end VerifiedExternC.Replay

def main (args : List String) : IO UInt32 := do
  let (setup, inv, record, mod) ← match args with
    | ["--setup", s, "--inventory", i, "--record", r, m] => pure (s, i, some r, m)
    | ["--setup", s, "--inventory", i, m] => pure (s, i, none, m)
    | _ => IO.eprintln VerifiedExternC.Replay.usage; return 2
  match ← (VerifiedExternC.Replay.run setup inv (record.map (⟨·⟩)) mod).run.toBaseIO with
  | .ok (.ok ()) => return 0
  | .ok (.error e) => IO.eprintln s!"verified_extern_replay: {mod}: {e}"; return 1
  | .error e => IO.eprintln s!"verified_extern_replay: {mod}: {e}"; return 1
