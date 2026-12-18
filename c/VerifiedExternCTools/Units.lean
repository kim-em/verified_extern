/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Common
import LeanCFrontendEmbed

/-!
# `verified_extern_c_units --setup <setup.json> [--all | --lean-file <F>] <module> <out.json>`

A module's C units. Run by the `verified_extern.o` facet, after the reader
(`verified_extern_c_read`) has accepted the module, with `--lean-file` (the module's source); with
`--all`, by the image check on an executable's root, for the bindings of every module it imports
(the image's inventory). It imports the module from the exact artifacts Lake fetched (`--setup`,
`importExact`), and writes, for each C binding whose manifest the module itself holds (with
`--all`, any module of the environment), its module, declaration, symbol, C prototype and spec,
with a hash of the spec's statement (`Expr.hash`, which the replay compares), and its C unit: its
constant in core's name encoding, its logical name, its manifest and its identity hash
(`UnitRecord.hash`). Each binding is first checked again here with the reader's own check and the
C validator (`checkOne`, `cValidator`), so that everything written comes from a binding the reader
accepts, in this very environment.

With `--lean-file`, it also checks each unit against lean-c-frontend's pinned environment
(`checkUnit`), with the frontend's own code, at the commit this package requires (this file is not
a `module`, so it can import the frontend), and writes what the facet compiles: the unit's bytes
(`Included.source`), the directory its quoted includes search, the manifest's search list with the
real directory of each root, its macros, and every file the record pins with its SHA-256.
-/

open Lean VerifiedExtern VerifiedExtern.Reader VerifiedExternC

namespace VerifiedExternC.Units


/-- The C dialect of the `clang` level (`pinnedFlags` in `c/lakefile.lean`, #18): a manifest must
give it. -/
def pinnedDialect : String := "gnu17"

/-- The target of the C backend's objects. -/
def pinnedTarget : String := "x86_64-linux"

/-- The expected record of `u`, checked in beside its manifest `manifest`, and whether `u` is a
primary file (`include_c`, `M.records/`) or an inline unit (`inline_c`, `M.inline-records/`): the
one of the two expected records whose literal is the unit's record exactly. -/
def expectedRecord (l : LeanCFrontend.Pinned.Loaded) (manifest : String) (u : UnitRecord) :
    ExceptT String IO (LeanCFrontend.Pinned.Record × Bool × String) := do
  let src := l.manifest.source ++ "/"
  let candidates := (if u.main.startsWith src then
      #[(LeanCFrontend.Pinned.recordPath manifest (u.main.drop src.length).toString, true)] else #[]) ++
    #[(LeanCFrontend.Pinned.inlineRecordPath manifest u.main, false)]
  let mut seen := #[]
  for (p, file) in candidates do
    unless ← System.FilePath.pathExists p do continue
    seen := seen.push p
    let r ← match LeanCFrontend.Pinned.Record.parse (← IO.FS.readFile p) with
      | .ok r => pure r
      | .error e => throw s!"the expected record {p} is not one: {e}"
    if toExpr r == u.record then return (r, file, p)
  if seen.isEmpty then
    throw s!"the unit `{u.const}` has no expected record beside its manifest {manifest} (looked \
      for {candidates.toList.map (·.1)}): run `lake exe lean-cfront-embed update` (or \
      `update-inline`), then rebuild the module"
  throw s!"the record of the unit `{u.const}` is not the expected record {seen.toList} checked in \
    beside its manifest {manifest}: the expected record changed after the module was elaborated, \
    so rebuild the module (with the library's `cRecords` target in its `extraDepTargets`, Lake does \
    that by itself; see the consumer setup in verified_extern's `c/lakefile.lean`)"

/-- The real disk path of the logical path `p` of `l`, or the frontend header it names. -/
def place (l : LeanCFrontend.Pinned.Loaded) (p : String) : ExceptT String IO (Lean.Json) := do
  match LeanCFrontend.Pinned.resolve l.manifest l.dirs p with
  | .error e => throw e
  | .ok (.frontend n) => return Json.mkObj [("frontend", n)]
  | .ok (.disk d) =>
    let real ← try pure (← IO.FS.realPath d).toString
      catch e => throw s!"cannot resolve `{p}` ({d}): {e}"
    return Json.mkObj [("disk", real)]

/-- The checks of the unit `u` of the module whose source is `leanFile`, against lean-c-frontend's
pinned environment, and what the facet compiles (see the module doc). In order: the manifest the
unit's locator names, in the Lake package of `leanFile`, is a file there and not a symbolic link
(`Embed.manifestLocator` gives the locator back); it loads with Lake's toolchain `sysroot` for the
toolchain roots, has the pinned dialect and target, binds no machine root (only directories of the
package and of the toolchain, and the frontend's headers) and is the manifest the record was made
with; the unit's record is the expected record checked in beside it (`expectedRecord`); the replay
of that record against the disk (`LeanCFrontend.Pinned.replay`, every lookup, read and query: what
`lean-cfront-embed check` does) observes it again; and a primary file's bytes, `Included.source`,
are those of the record's first read. -/
def checkUnit (u : UnitRecord) (leanFile sysroot : String) : ExceptT String IO Json := do
  let what := s!"the unit `{u.const}`"
  let rootE : Except String String ← (LeanCFrontend.Embed.packageRoot leanFile : IO _)
  let root ← match rootE with
    | .ok r => pure r
    | .error e => throw s!"{what}: {e}"
  let manifest := LeanCFrontend.Pinned.joinDisk root u.manifestPath
  unless ← System.FilePath.pathExists manifest do
    throw s!"the manifest {manifest} of {what} does not exist (its locator is \
      `{u.manifestPath}`); restore it, or rebuild the module"
  let locE : Except String String ← (LeanCFrontend.Embed.manifestLocator leanFile manifest : IO _)
  let loc ← match locE with
    | .ok p => pure p
    | .error e => throw s!"the manifest of {what}: {e}"
  unless loc == u.manifestPath do
    throw s!"the manifest of {what} has the locator `{u.manifestPath}`, but {manifest} has the \
      locator `{loc}`"
  let lE : Except String LeanCFrontend.Pinned.Loaded ←
    (LeanCFrontend.Pinned.load manifest (some sysroot) : IO _)
  let l ← match lE with
    | .ok l => pure l
    | .error e => throw s!"the manifest of {what}: {e}"
  let m := l.manifest
  unless m.dialect.name == pinnedDialect do
    throw s!"the manifest {manifest} of {what} gives the dialect `{m.dialect.name}`; the C \
      backend compiles `{pinnedDialect}` only (`-std={pinnedDialect}`), so the manifest must give \
      it"
  -- `NDEBUG` is required for C externs (PLAN.md, *The supported configuration*): the last of the
  -- manifest's macros that names it must define it.
  let ndebug := m.macros.toList.reverse.find? fun
    | .define a => (a.splitOn "=").head! == "NDEBUG"
    | .undef n => n == "NDEBUG"
  unless ndebug matches some (.define _) do
    throw s!"the manifest {manifest} of {what} does not define `NDEBUG`; the C backend requires \
      it for C externs, so the manifest's macros must end with `\{\"define\": \"NDEBUG\"}`"
  unless m.target.name == pinnedTarget do
    throw s!"the manifest {manifest} of {what} gives the target `{m.target.name}`; the C backend \
      compiles for `{pinnedTarget}` only"
  for r in m.roots do
    if r.kind == .machine then
      throw s!"the manifest {manifest} of {what} has the machine root `{r.name}`, bound outside \
        the checkout and the toolchain; the C backend takes package, toolchain and frontend roots \
        only"
  unless m.digest == u.manifestDigest do
    throw s!"the manifest {manifest} of {what} is not the one its record was made with (SHA-256 \
      {m.digest}, but the record has {u.manifestDigest}); rebuild the module"
  let (r, file, recPath) ← expectedRecord l manifest u
  if let some why ← LeanCFrontend.Pinned.replay l r then
    throw s!"the record {recPath} of {what} does not hold on the disk any more: {why}; rebuild the \
      module (with the library's `cRecords` target in its `extraDepTargets`, see the consumer \
      setup in verified_extern's `c/lakefile.lean`), after `lake exe lean-cfront-embed update` if \
      the change is meant"
  let sha := LeanCFrontend.Sha256.hexDigest u.source
  if file then
    unless r.events[0]? == some (.read u.main (some sha)) do
      throw s!"the source of {what} (SHA-256 {sha}) is not the primary file its record reads first"
  let some text := String.fromUTF8? u.source
    | throw s!"the source of {what} is not UTF-8"
  -- The directory a quoted include of the unit searches first: that of its logical name.
  let dir := match u.main.revFind? (· == '/') with
    | some p => u.main.extract u.main.startPos p
    | none => u.main
  let lookup ← match LeanCFrontend.Pinned.resolve m l.dirs dir with
    | .ok (.disk d) => pure (← IO.FS.realPath d).toString
    | _ => throw s!"the directory `{dir}` of {what} is not a directory of the disk"
  let mut reads := #[]
  for e in r.events do
    match e with
    | .read p (some h) =>
      reads := reads.push (Json.mkObj [("path", p), ("sha256", h), ("at", ← place l p)])
    | .read p none => throw s!"the record of {what} reads `{p}`, which could not be read"
    | _ => pure ()
  let roots := l.realDirs.map fun (r, d) => Json.mkObj [("name", r.name), ("system", r.system),
    ("search", r.search), ("frontend", r.kind == .frontend), ("dir", (d.map Json.str).getD .null)]
  let macros := m.macros.map fun
    | .define a => Json.arr #["define", a]
    | .undef n => Json.arr #["undef", n]
  return Json.mkObj [("kind", if file then "file" else "inline"), ("source", text),
    ("manifestFile", manifest), ("record", recPath), ("lookupDir", lookup),
    ("dialect", m.dialect.name), ("roots", Json.arr roots), ("macros", Json.arr macros),
    ("reads", Json.arr reads)]

end VerifiedExternC.Units

open VerifiedExternC.Units in
def main (args : List String) : IO UInt32 := do
  let (mode, args) := match args with
    | "--setup" :: setup :: "--all" :: rest => (some none, "--setup" :: setup :: rest)
    | "--setup" :: setup :: "--lean-file" :: f :: rest => (some (some f), "--setup" :: setup :: rest)
    | _ => (none, args)
  let usage := "usage: verified_extern_c_units --setup <setup.json> [--all | --lean-file <F>] \
    <module> <out.json>"
  let some leanFile? := mode | IO.eprintln usage; return 2
  let all := leanFile?.isNone
  let ["--setup", setup, modS, out] := args | IO.eprintln usage; return 2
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
  let idxs := if all then (List.range env.header.moduleNames.size).toArray else #[idx.toNat]
  for i in idxs do
    let owner := env.header.moduleNames[i]!
    for n in env.header.moduleData[i]!.constNames do
      unless (match n with | .str _ s => s == manifestSuffix | _ => false) do continue
      if let .error e ← (checkOne env csimp [cValidator] owner n).run then
        IO.eprintln s!"verified_extern_c_units: {owner}: {e}"; return 1
      let some (.defnInfo { value := .lit (.strVal text), .. }) := env.find? n
        | IO.eprintln s!"verified_extern_c_units: `{n}` is not a string literal"; return 1
      let m ← match Manifest.parse text with
        | .ok m => pure m
        | .error e => IO.eprintln s!"verified_extern_c_units: `{n}`: {e}"; return 1
      let units ← match manifestUnits m with
        | .ok us => pure us
        | .error e => IO.eprintln s!"verified_extern_c_units: {e}"; return 1
      let some spec := env.find? m.spec
        | IO.eprintln s!"verified_extern_c_units: the spec `{m.spec}` is missing"; return 1
      let mut us := #[]
      for u in units do
        let c ← match ← (runMeta env (unitRecord u) |>.toBaseIO) with
          | .ok c => pure c
          | .error e => IO.eprintln s!"verified_extern_c_units: `{m.decl}`: {e}"; return 1
        let base := [("const", (nameToJson u).compress), ("name", u.toString), ("main", c.main),
          ("manifestPath", c.manifestPath), ("sourceHash", c.hash)]
        let extra ← match leanFile? with
          | none => pure []
          | some f => match ← (checkUnit c f sysroot.toString).run with
            | .ok (.obj kvs) => pure (kvs.toList.map fun (k, v) => (k, v))
            | .ok _ => pure []
            | .error e => IO.eprintln s!"verified_extern_c_units: {e}"; return 1
        us := us.push (Json.mkObj (base.map (fun (k, v) => (k, Json.str v)) ++ extra))
      recs := recs.push <| Json.mkObj [("module", owner.toString), ("decl", m.decl.toString),
        ("symbol", m.symbol), ("cPrototype", m.cPrototype), ("spec", m.spec.toString),
        ("specTypeHash", toString spec.type.hash),
        ("compiler", (m.compiler.map (·.toString)).getD ""), ("units", Json.arr us)]
  IO.FS.writeFile out ((Json.arr recs).compress ++ "\n")
  return 0
