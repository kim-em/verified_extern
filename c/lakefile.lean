/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lake
open Lake DSL System

/-! The C backend (PLAN.md, *Components*): `VerifiedExternC`, its reader, and the
`verified_extern.o` facet that compiles each module's frozen C unit with clang (the `clang`
level, PLAN.md *Compilers and guarantee levels*).

**Draft (decision 9 a):** built against stand-ins for the unpublished producers (`StandIn/`). -/

package verified_extern_c where
  leanOptions := #[⟨`autoImplicit, false⟩, ⟨`relaxedAutoImplicit, false⟩,
    ⟨`warningAsError, true⟩]

require verified_extern_core from "../core"

/-- STAND-INS for `lean-c-frontend` milestone 16 and `lean-ffi-proofs` milestone 1. -/
lean_lib StandIn where
  globs := #[.submodules `StandIn]

@[default_target] lean_lib VerifiedExternC where
  roots := #[`VerifiedExternC]
  globs := #[.andSubmodules `VerifiedExternC]

lean_lib VerifiedExternCTools where
  globs := #[.submodules `VerifiedExternCTools]

/-- The reader with the C backend's validator. -/
lean_exe verified_extern_c_read where
  root := `VerifiedExternCTools.Read
  supportInterpreter := true

/-- The frozen units of a module, for the facet. -/
lean_exe verified_extern_c_units where
  root := `VerifiedExternCTools.Units
  supportInterpreter := true

/-! ## The `verified_extern.o` facet

For a module `M`, the facet:
1. refuses a compiler other than the toolchain's own clang (`LEAN_CC` set, or Lake's C compiler
   not `bin/clang` under the Lean sysroot), and records `clang --version` in its trace;
2. in `--no-build` mode, fails before touching its outputs (it is evidence only for the build that
   runs it, so it is never up to date);
3. runs the C reader (`verified_extern_c_read`) on `M` and requires it to succeed; then
   `verified_extern_c_units` lists the C bindings whose manifests `M` holds, each checked again by
   the reader's check, with their frozen unit. Both import `M` and its imports from the exact
   artifacts Lake fetched for this build (`setup.json`, below);
4. checks that the frozen bytes are the current bytes of the file the unit records, relative to
   `M`'s source directory (a stand-in for the frontend's header record), unless the unit is inline
   (`inline_c`, recorded by the frozen unit's own flag);
5. compiles the frozen bytes with the toolchain's clang at the pinned flags, with the original
   file's directory (for an inline unit, `M`'s source directory) on the quoted-include path,
   after EmitC's declaration of each bound symbol
   (`-Wmissing-prototypes -Werror`), so a definition of another type, or of a symbol with no
   declaration, fails the build;
6. reads the object's symbol table (`readelf`, strictly: a line it cannot parse fails) and requires
   (PLAN.md, *Every entry into the C units is admitted*): every global or undefined name is a C
   identifier; the global definitions are exactly the verified symbols, each once, a strong
   `FUNC` in `.text` or a `.text.*` section, with no other symbol at its section and address (no
   alias); no undefined reference to a verified prefix (milestone 1's units call no verified
   symbol; the full link audit is later); and no alias, `.set`, `.symver`, `ifunc` or `weakref`
   in the source.

Milestone 1 allows one unit per module (Lake's `nativeFacets` gives one file per facet). A module
with no C binding gets an empty object. Nothing is cached as evidence.

A consumer declares the facet and adds it to its library's native facets:

```
module_data verified_extern.o : FilePath

lean_lib MyLib where
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]
```
-/

/-- The pinned clang flags of the `clang` level. -/
def pinnedFlags : Array String := #["-O2", "-DNDEBUG", "-fPIC", "-std=c11"]

/-- The C backend's package. -/
def cPackage : FetchM Package := do
  let some p := (← getWorkspace).findPackageByName? `verified_extern_c
    | error "verified_extern: the package `verified_extern_c` is not in the workspace"
  return p

/-- The C backend's executable `n`. -/
def cExe (n : Lean.Name) : FetchM LeanExe := do
  let some e := (← cPackage).findLeanExe? n
    | error s!"verified_extern: the package `verified_extern_c` has no executable `{n}`"
  return e

/-- Run a command and return its standard output, failing the job otherwise. -/
def runOut (cmd : String) (args : Array String) : JobM String := do
  let out ← IO.Process.output { cmd, args }
  unless out.exitCode == 0 do
    error s!"verified_extern: `{cmd} {" ".intercalate args.toList}` failed:\n{out.stderr}"
  return out.stdout

/-- Whether `s` is a C identifier (ASCII). -/
def isCIdent (s : String) : Bool :=
  match s.toList with
  | c :: cs => (c.isAlpha || c == '_') && cs.all (fun c => c.isAlphanum || c == '_')
  | [] => false

/-- The verified prefixes (`Hygiene.verifiedPrefixes` in `core`). -/
def verifiedPrefixes : List String := ["vx_", "asm_extern_"]

/-- The whitespace-separated fields of a line. -/
def fields (l : String) : List String :=
  (l.split (fun c => c == ' ' || c == '\t')).toList.map (·.toString) |>.filter (· ≠ "")

/-- One entry of `readelf --wide -s`. -/
structure ElfSym where
  value : String
  type : String
  bind : String
  ndx : String
  name : String

/-- The entries of `readelf --wide -s` of a relocatable object: one `.symtab` and nothing else.
Every line is the table's title, its column header, or an entry of exactly 7 fields (no name) or 8
(a name without whitespace); anything else, or an entry count other than the title's, fails. -/
def parseSymtab (out : String) : Except String (Array ElfSym) := do
  let mut syms := #[]
  let mut want? : Option Nat := none
  for l in out.splitOn "\n" do
    if l.trimAscii.isEmpty then continue
    match fields l with
    | ["Symbol", "table", "'.symtab'", "contains", n, e] =>
      unless want?.isNone && (e == "entries:" || e == "entry:") do
        throw s!"an unexpected symbol table title `{l}`"
      want? := n.toNat?
      if want?.isNone then throw s!"an unexpected symbol table title `{l}`"
    | ["Num:", "Value", "Size", "Type", "Bind", "Vis", "Ndx", "Name"] => pure ()
    | num :: value :: _size :: type :: bind :: _vis :: ndx :: rest =>
      unless num.endsWith ":" && (num.dropEnd 1).toString.toNat? == some syms.size do
        throw s!"a malformed symbol table line `{l}`"
      let name ← match rest with
        | [] => pure ""
        | [n] => pure n
        | _ => throw s!"a malformed symbol table line (a name with whitespace?) `{l}`"
      syms := syms.push { value, type, bind, ndx, name }
    | _ => throw s!"a malformed symbol table line `{l}`"
  unless want? == some syms.size do
    throw s!"the symbol table has {syms.size} entries, not the {want?} its title gives"
  return syms

/-- The name and flags of section `ndx` in `readelf --wide -S`, if its line is exactly
`[ndx] name type address offset size entsize flags link info align`. -/
def sectionOf (out : String) (ndx : String) : Option (String × String) := Id.run do
  for l in out.splitOn "\n" do
    match l.trimAscii.toString.splitOn "]" with
    | idx :: rest =>
      unless idx.startsWith "[" && (idx.drop 1).trimAscii.toString == ndx do continue
      match fields ("]".intercalate rest) with
      | [name, _type, _addr, _off, _size, _es, flags, _lk, _inf, _al] => return some (name, flags)
      | _ => return none
    | [] => continue
  return none

/-- The problems of the object `o` of `mod`'s unit, whose verified symbols are `syms`
(step 6). -/
def objectProblem? (mod : Lean.Name) (o : FilePath) (syms : Array String) :
    JobM (Option String) := do
  let entries ← match parseSymtab (← runOut "readelf" #["--wide", "-s", o.toString]) with
    | .ok es => pure es
    | .error e => return some s!"the object of `{mod}` has {e}"
  let sections ← runOut "readelf" #["--wide", "-S", o.toString]
  let unit := s!"the C unit of `{mod}`"
  for e in entries do
    let undef := e.ndx == "UND"
    if (e.bind != "LOCAL" || undef) && e.name != "" && !isCIdent e.name then
      return some s!"{unit} has the global or undefined symbol `{e.name}`, which is not a C \
        identifier"
    if undef && e.name != "" then
      if let some p := verifiedPrefixes.find? (e.name.startsWith ·) then
        return some s!"{unit} refers to `{e.name}`, in the verified prefix `{p}`; milestone 1's \
          units may not call verified symbols"
    if e.bind != "LOCAL" && !undef then
      unless syms.contains e.name do
        return some s!"{unit} defines the global symbol `{e.name}`, which is not one of its \
          verified symbols {syms.toList}; make it `static`"
  for s in syms do
    let defs := entries.filter fun e => e.name == s && e.ndx != "UND"
    let some d := defs[0]? | return some s!"{unit} does not define `{s}`"
    unless defs.size == 1 do return some s!"{unit} defines `{s}` {defs.size} times"
    unless d.bind == "GLOBAL" do
      return some s!"{unit} defines `{s}` with the binding `{d.bind}`; a verified symbol must be \
        a strong global definition"
    unless d.type == "FUNC" do
      return some s!"{unit} defines `{s}` as a `{d.type}` symbol; a verified symbol must be a \
        function (`FUNC`)"
    let some (sec, flags) := sectionOf sections d.ndx
      | return some s!"{unit} defines `{s}` in the section {d.ndx}, whose header cannot be read"
    let text := sec == ".text" || sec.startsWith ".text."
    unless text && flags.contains 'A' && flags.contains 'X' do
      return some s!"{unit} defines `{s}` in the section `{sec}` ({flags}), not `.text` or \
        `.text.*`"
    for e in entries do
      if e.name != s && e.type != "SECTION" && e.ndx == d.ndx && e.value == d.value then
        return some s!"{unit} has the symbol `{e.name}` at the address of `{s}` (an alias); a \
          verified symbol may have no alias"
  return none

/-- Constructs that can rename or alias a symbol; the object checks catch their effect, and the
source may not use them at all (step 6). -/
def aliasTokens : List String := ["alias", ".set", ".symver", "ifunc", "weakref", ".equ"]

module_facet verified_extern.o (mod : Module) : FilePath := do
  -- 1. The compiler: the toolchain's own clang, which Lake uses when `LEAN_CC` is unset.
  if let some cc ← IO.getEnv "LEAN_CC" then
    error s!"verified_extern: `LEAN_CC` is set (`{cc}`); the `clang` level compiles with the Lean \
      toolchain's own clang only, so unset `LEAN_CC`"
  let lean ← getLeanInstall
  let pinnedCc := lean.sysroot / "bin" / "clang"
  if lean.customCc || lean.cc != pinnedCc then
    error s!"verified_extern: Lake's C compiler is `{lean.cc}`, not the toolchain's `{pinnedCc}`"
  let readJob ← (← cExe `verified_extern_c_read).exe.fetch
  let unitsJob ← (← cExe `verified_extern_c_units).exe.fetch
  -- 3. The exact artifacts: `M`'s and those of every workspace module it imports, as Lake fetched
  -- them for this build. With Lake's artifact cache on (`LAKE_ARTIFACT_CACHE`) and full
  -- restoration off, a fetched `.olean` may exist only in the cache, so the copy that `LEAN_PATH`
  -- finds is missing or stale. Rather than materialise them (which writes into build directories
  -- the cache owns) or compare hashes after the import (which still reads the search path), the
  -- helpers get the paths themselves, in `lean --setup`'s format, and Lean reads those files;
  -- every other module they load must be the toolchain's own (`Reader.importExact`).
  let imports ← (← mod.transImports.fetch).await
  -- Every part, at the private level the helpers import at: `.olean` (with `.olean.server` and
  -- `.olean.private` for a `module`), and `.ir.sig` and `.ir` (Lake's `importAllArts` omits the
  -- private part).
  let artJobs ← (imports.push mod).mapM fun m => do
    return (← m.irArts.fetch).map fun a =>
      (m.name, Lean.ImportArtifacts.ofArrays #[
        #[a.olean.path] ++ (a.oleanServer?.map (·.path)).toArray ++
          (a.oleanPrivate?.map (·.path)).toArray,
        (a.irSig?.map (·.path)).toArray ++ (a.ir?.map (·.path)).toArray])
  let artsJob := Job.collectArray artJobs
  let dir := mod.pkg.buildDir / "verified_extern" / mod.name.toString
  let env ← getAugmentedEnv
  let some srcDir := mod.leanFile.parent
    | error s!"verified_extern: `{mod.name}` has no source directory"
  ((readJob.zipWith (·, ·) unitsJob).zipWith (·, ·) artsJob).mapM fun ((reader, lister), arts) => do
    -- 2. `--no-build`: the object is evidence only for the build that makes it.
    if ← getNoBuild then
      modify ({· with wantsRebuild := true})
      error s!"verified_extern: the `verified_extern.o` facet of `{mod.name}` runs on every build \
        and is never up to date; a build is required (without `--no-build`)"
    let version := ((← runOut lean.cc.toString #["--version"]).splitOn "\n").head!
    unless version.startsWith "clang version " do
      error s!"verified_extern: `{lean.cc} --version` gives `{version}`, not clang's"
    if ← dir.pathExists then IO.FS.removeDirAll dir
    IO.FS.createDirAll (dir / "src")
    let setupFile := dir / "setup.json"
    let setup : Lean.ModuleSetup :=
      { name := mod.name, importArts := arts.foldl (fun m (n, a) => m.insert n a) {} }
    IO.FS.writeFile setupFile (Lean.toJson setup).compress
    let readArgs := #["--setup", setupFile.toString, mod.name.toString]
    proc { cmd := reader.toString, args := readArgs, env } (quiet := true)
    let unitsFile := dir / "units.json"
    let unitsArgs := readArgs.push unitsFile.toString
    proc { cmd := lister.toString, args := unitsArgs, env } (quiet := true)
    let recs ← match Lean.Json.parse (← IO.FS.readFile unitsFile) with
      | .ok (.arr rs) => pure rs
      | _ => error s!"verified_extern: cannot read {unitsFile}"
    let field (r : Lean.Json) (k : String) : JobM String :=
      match r.getObjValAs? String k with
      | .ok s => pure s
      | .error _ => error s!"verified_extern: {unitsFile}: a record has no `{k}`"
    let oFile := dir / "verified_extern.o"
    let cFile := dir / "src" / "unit.c"
    let mut syms := #[]
    let mut decls := "#include <lean/lean.h>\n"
    -- The unit: its constant (core's encoding), its name, its file (`none` if inline) and its
    -- source.
    let mut unit? : Option (String × String × Option String × String) := none
    for r in recs do
      let sym ← field r "symbol"
      syms := syms.push sym
      decls := decls ++ (← field r "cPrototype") ++ "\n"
      let us := (r.getObjValAs? (Array Lean.Json) "units").toOption.getD #[]
      let some u := us[0]? | error s!"verified_extern: `{sym}` names no unit"
      let inline ← match u.getObjValAs? Bool "inline" with
        | .ok b => pure b
        | .error _ => error s!"verified_extern: {unitsFile}: a unit has no `inline`"
      let file ← field u "file"
      let this := (← field u "const", ← field u "name", if inline then none else some file,
        ← field u "source")
      match unit? with
      | none => unit? := some this
      | some (c, n, _, _) =>
        unless c == this.1 do
          error s!"verified_extern: `{mod.name}` binds symbols of the units `{n}` and \
            `{this.2.1}`; milestone 1 allows one frozen unit per module"
    let mut quoteDirs := #[]
    match unit? with
    | none => IO.FS.writeFile cFile "/* no verified C unit */\n"
    | some (_, _, none, source) =>
      -- An inline unit (`inline_c`, recorded by the constructor's flag, not by its file name) has
      -- no file to compare; its quoted includes resolve relative to the module's directory.
      IO.FS.writeFile cFile source
      quoteDirs := #["-iquote", srcDir.toString]
    | some (_, n, some file, source) =>
      -- 4. The frozen bytes are the file's (as asm_extern's `include_asm` guard requires).
      let orig := srcDir / file
      unless ← orig.pathExists do
        error s!"verified_extern: the frozen unit `{n}` of `{mod.name}` records the file \
          `{file}`, but `{orig}` does not exist; rebuild the module (`lake build {mod.name}`) \
          after restoring it, or fix the unit"
      unless (← IO.FS.readBinFile orig) == source.toUTF8 do
        error s!"verified_extern: the frozen unit `{n}` of `{mod.name}` differs from its file \
          `{orig}` on disk; rebuild the module (`lake build {mod.name}`) so that `include_c` \
          freezes the file again"
      IO.FS.writeFile cFile source
      if let some d := orig.parent then quoteDirs := quoteDirs ++ #["-iquote", d.toString]
    let declsFile := dir / "decls.h"
    IO.FS.writeFile declsFile decls
    -- 5. The toolchain's `lean.h` and its own C flags (`lean.ccFlags`: its sysroot, and its
    -- freestanding headers only, `-nostdinc`), as Lake compiles the Lean-generated callers; then
    -- the pinned flags. The unit is compiled from `dir`, by a relative path, so that the object's
    -- file symbol does not depend on the build directory; `unit.c` is alone in `src/`, so a quoted
    -- include finds the files next to the original (`-iquote`), or next to the module for an
    -- inline unit, not the facet's own.
    let ccArgs := #["-c", "-o", "verified_extern.o", "src/unit.c",
      "-I", lean.includeDir.toString] ++ quoteDirs ++
      lean.ccFlags ++ #["-include", declsFile.toString,
      "-Wall", "-Wmissing-prototypes", "-Werror"] ++ pinnedFlags
    proc { cmd := lean.cc.toString, cwd := some dir, args := ccArgs } (quiet := true)
    -- 6. The symbols.
    if let some p ← objectProblem? mod.name oFile syms then error s!"verified_extern: {p}"
    if let some (_, n, _, source) := unit? then
      if let some t := aliasTokens.find? (source.contains ·) then
        error s!"verified_extern: the C unit `{n}` of `{mod.name}` contains `{t}`; a unit may not \
          alias or rename symbols"
    let bytes ← IO.FS.readBinFile oFile
    setTrace (.ofHash ((Hash.ofByteArray bytes).mix (Hash.ofString version))
      s!"verified_extern object of {mod.name}, by {version}")
    return oFile

/-! ## Examples

Milestone 1's exit, SipHash-1-3 and FNV-1a on a word; and xorshift64 (`Examples.Xorshift`, imported
by neither executable) and doubling, an inline unit (`Examples.Double`). -/

/-- The C files (`.c`, `.h`) under `rel`, traced by their paths relative to the package as well as
their bytes, so that a rename re-elaborates the modules that freeze them (Lake's `input_dir` traces
the bytes only). -/
def cSources (pkg : Package) (rel : FilePath) : FetchM (Job (Array FilePath)) := Job.async do
  let root := pkg.dir / rel
  let ps ← (← root.walkDir).filterM fun p =>
    return !(← p.isDir) && (p.extension == some "c" || p.extension == some "h")
  let ps := ps.qsort (toString · < toString ·)
  for p in ps do
    let r := (p.toString.dropPrefix (pkg.dir.toString ++ "/")).toString
    addTrace (.ofHash (Hash.ofString r) s!"path {r}")
    addTrace (← computeTrace (TextFilePath.mk p))
  return ps

/-- The examples' C units: a change, or a rename, re-elaborates the modules that freeze them. -/
target example_sources pkg : Array FilePath := cSources pkg "examples/Examples"

lean_lib Examples where
  srcDir := "examples"
  globs := #[.submodules `Examples]
  needs := #[example_sources]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- The examples' test vectors. -/
lean_exe c_examples_demo where
  srcDir := "examples"
  root := `ExamplesDemo

/-- The examples' difftest. -/
lean_exe c_examples_difftest where
  srcDir := "examples"
  root := `ExamplesDifftest

/-! ## Must-fail fixtures (scripts/c-backend.sh)

Each module of `CRejectFacet` is accepted by the attribute but must fail its `verified_extern.o`
facet. Not part of any default target. The attribute's must-fail fixtures (`Reject.NotLiteral`,
`Reject.InlineNotLiteral`, `Reject.Lvcc`, `Reject.NotScalar`) are elaborated by the script alone. -/

target reject_sources pkg : Array FilePath := cSources pkg "tests/Reject"

lean_lib CRejectFacet where
  srcDir := "tests"
  roots := #[`Reject.WrongType, `Reject.ExtraGlobal, `Reject.Undefined, `Reject.Alias, `Reject.Data,
    `Reject.CallsVerified, `Reject.Whitespace, `Reject.Stale, `Reject.Missing, `Reject.SetAlias]
  needs := #[reject_sources]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]
