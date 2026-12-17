/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lake
open Lake DSL System

/-! The C backend (PLAN.md, *Components*): `VerifiedExternC`, its reader, and the
`verified_extern.o` facet that compiles each module's C unit with clang (the `clang`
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

/-- The C units of a module, for the facet. -/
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
   the reader's check, with their C unit. Both import `M` and its imports from the exact
   artifacts Lake fetched for this build (`setup.json`, below);
4. checks that the unit's bytes, as recorded when `M` was elaborated, are the current bytes of the
   file the unit records, relative to `M`'s source directory (a stand-in for the frontend's header
   record), unless the unit is inline (`inline_c`, recorded by the C unit's own flag);
5. compiles those bytes with the toolchain's clang at the pinned flags, in a cleared
   environment (`toolEnv`), with the original file's directory (for an inline unit, `M`'s source
   directory) on the quoted-include path, after EmitC's declaration of each bound symbol
   (`-Wmissing-prototypes -Werror`), so a definition of another type, or of a symbol with no
   declaration, fails the build;
6. reads the object's symbol table from the ELF file itself (`readElf`) and requires (PLAN.md,
   *Every entry into the C units is admitted*): every global or undefined name is a C identifier;
   the global definitions are exactly the verified symbols, each once, a strong `FUNC` in an
   executable `.text` or `.text.*` section, with no other symbol at its section and address; and no
   undefined reference to a verified prefix (milestone 1's units call no verified symbol; the full
   link audit is later);
7. scans the preprocessed unit (`sourceProblem?`): no `asm` (so no assembler label), no pragma, and
   no attribute that aliases, weakens or renames a symbol.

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

/-- The environment of the tools the facet runs on C (clang): none inherited, only `LC_ALL=C`.
Clang honours variables such as `CPATH`, `C_INCLUDE_PATH`, `COMPILER_PATH` or
`CCC_OVERRIDE_OPTIONS` even under `-nostdinc`, so a developer's shell could change what the pinned
profile compiles; clearing them all, rather than refusing a list, also covers the ones no list
names (PLAN.md, *The supported configuration*). -/
def toolEnv : Array (String × Option String) := #[("LC_ALL", some "C")]

/-- Run a command in the cleared environment (`toolEnv`) and return its standard output, failing
the job otherwise. -/
def runOut (cmd : String) (args : Array String) (cwd : Option FilePath := none) : JobM String := do
  let out ← IO.Process.output { cmd, args, cwd, env := toolEnv, inheritEnv := false }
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

/-! ### The object's symbol table, read from the ELF file itself

No text tool sits between the bytes and the check: names are the exact bytes of the string table
(no padding trimmed, no locale), and every offset is bounds-checked. -/

/-- One symbol of an ELF64 `.symtab`. -/
structure ElfSym where
  name : String
  bind : Nat
  type : Nat
  shndx : Nat
  value : Nat

/-- One section header: its name and its type and flags. -/
structure ElfSec where
  name : String
  type : Nat
  flags : Nat
  deriving Inhabited

/-- Little-endian unsigned integer of `n` bytes at `off`. -/
def le (b : ByteArray) (off n : Nat) : Except String Nat := do
  unless off + n ≤ b.size do throw s!"a read past the end of the object (offset {off})"
  return (List.range n).foldr (fun i acc => acc * 256 + (b.get! (off + i)).toNat) 0

/-- The NUL-terminated UTF-8 string at `off` of the string table `[start, start + size)`. -/
def cstr (b : ByteArray) (start size off : Nat) : Except String String := do
  unless off < size && start + size ≤ b.size do throw "a name outside its string table"
  let mut i := start + off
  while i < start + size && b.get! i != 0 do i := i + 1
  unless i < start + size do throw "an unterminated name"
  match String.fromUTF8? (b.extract (start + off) i) with
  | some s => return s
  | none => throw "a name that is not UTF-8"

def bindName : Nat → String
  | 0 => "LOCAL" | 1 => "GLOBAL" | 2 => "WEAK" | 10 => "GNU_UNIQUE" | n => s!"binding {n}"

def typeName : Nat → String
  | 0 => "NOTYPE" | 1 => "OBJECT" | 2 => "FUNC" | 3 => "SECTION" | 4 => "FILE"
  | 5 => "COMMON" | 6 => "TLS" | 10 => "IFUNC" | n => s!"type {n}"

/-- The sections and the symbols of a relocatable x86-64 ELF64 object, with exactly one symbol
table and no dynamic one. -/
def readElf (b : ByteArray) : Except String (Array ElfSec × Array ElfSym) := do
  unless b.size ≥ 64 && b.extract 0 4 == ⟨#[0x7f, 0x45, 0x4c, 0x46]⟩ do throw "no ELF header"
  unless (← le b 4 1) == 2 && (← le b 5 1) == 1 do throw "not little-endian ELF64"
  unless (← le b 16 2) == 1 && (← le b 18 2) == 62 do throw "not a relocatable x86-64 object"
  let shoff ← le b 40 8
  let shentsize ← le b 58 2
  let shnum ← le b 60 2
  let shstrndx ← le b 62 2
  unless shentsize == 64 && shnum > 0 && shstrndx < shnum do throw "unexpected section headers"
  let hdr (i off n : Nat) := le b (shoff + 64 * i + off) n
  let (strOff, strSize) := (← hdr shstrndx 24 8, ← hdr shstrndx 32 8)
  let mut secs := #[]
  for i in [0:shnum] do
    let name ← if i == 0 then pure "" else cstr b strOff strSize (← hdr i 0 4)
    let type ← hdr i 4 4
    let flags ← hdr i 8 8
    secs := secs.push { name, type, flags }
  let symtabs := (List.range shnum).filter fun i => secs[i]!.type == 2
  if (List.range shnum).any (fun i => secs[i]!.type == 11) then throw "a dynamic symbol table"
  let [st] := symtabs | throw s!"{symtabs.length} symbol tables"
  let (off, size, link, ent) := (← hdr st 24 8, ← hdr st 32 8, ← hdr st 40 4, ← hdr st 56 8)
  unless ent == 24 && size % 24 == 0 && link < shnum && secs[link]!.type == 3 do
    throw "an unexpected symbol table header"
  let (nOff, nSize) := (← hdr link 24 8, ← hdr link 32 8)
  let mut syms := #[]
  for k in [0:size / 24] do
    let e := off + 24 * k
    let nameOff ← le b e 4
    let info ← le b (e + 4) 1
    let name ← if nameOff == 0 then pure "" else cstr b nOff nSize nameOff
    let shndx ← le b (e + 6) 2
    let value ← le b (e + 8) 8
    syms := syms.push { name, bind := info / 16, type := info % 16, shndx, value }
  return (secs, syms)

/-- The problems of the object `o` of `mod`'s unit, whose verified symbols are `syms`
(step 6). -/
def objectProblem? (mod : Lean.Name) (o : FilePath) (syms : Array String) :
    JobM (Option String) := do
  let (secs, entries) ← match readElf (← IO.FS.readBinFile o) with
    | .ok r => pure r
    | .error e => return some s!"the object of `{mod}` is malformed: {e}"
  let unit := s!"the C unit of `{mod}`"
  for e in entries do
    let undef := e.shndx == 0
    if (e.bind != 0 || undef) && e.name != "" && !isCIdent e.name then
      return some s!"{unit} has the global or undefined symbol `{e.name}`, which is not a C \
        identifier"
    if undef && e.name != "" then
      if let some p := verifiedPrefixes.find? (e.name.startsWith ·) then
        return some s!"{unit} refers to `{e.name}`, in the verified prefix `{p}`; milestone 1's \
          units may not call verified symbols"
    if e.bind != 0 && !undef then
      unless syms.contains e.name do
        return some s!"{unit} defines the global symbol `{e.name}`, which is not one of its \
          verified symbols {syms.toList}; make it `static`"
  for s in syms do
    let defs := entries.filter fun e => e.name == s && e.shndx != 0
    let some d := defs[0]? | return some s!"{unit} does not define `{s}`"
    unless defs.size == 1 do return some s!"{unit} defines `{s}` {defs.size} times"
    unless d.bind == 1 do
      return some s!"{unit} defines `{s}` with the binding `{bindName d.bind}`; a verified symbol \
        must be a strong global definition"
    unless d.type == 2 do
      return some s!"{unit} defines `{s}` as a `{typeName d.type}` symbol; a verified symbol must \
        be a function (`FUNC`)"
    let some sec := (if d.shndx < 0xff00 then secs[d.shndx]? else none)
      | return some s!"{unit} defines `{s}` in the special section {d.shndx}"
    let text := sec.name == ".text" || sec.name.startsWith ".text."
    unless text && sec.type == 1 && sec.flags &&& 6 == 6 do
      return some s!"{unit} defines `{s}` in the section `{sec.name}`, not an executable \
        `.text` or `.text.*`"
    for e in entries do
      if e.name != s && e.type != 3 && e.shndx == d.shndx && e.value == d.value then
        return some s!"{unit} has the symbol `{e.name}` at the address of `{s}`; a verified \
          symbol may have no second name"
  return none

/-! ### The source scan

On the unit preprocessed with the same flags (`clang -E`), so that macros and token pasting cannot
hide a construct, over every line that comes from the unit or a header outside the Lean toolchain:
no `asm` (an assembler label renames a declaration, so a function never checked against EmitC's
declaration could take the bound name; top-level `asm` can define or rename symbols), no `#pragma`
(`weak`, `redefine_extname`), and no attribute (`__attribute__((…))` or `[[…]]`) naming `alias`,
`ifunc`, `weak`, `weakref` or `symver`. With no assembler label, the name of every function is its
C identifier, which the forced declarations check against EmitC's prototype. -/

/-- The C tokens of a line: identifiers and single punctuators, skipping literals. -/
def cTokens (l : String) : Array String := Id.run do
  let cs := l.toList.toArray
  let mut out := #[]
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c.isAlpha || c == '_' then
      let mut j := i
      while j < cs.size && (cs[j]!.isAlphanum || cs[j]! == '_') do j := j + 1
      out := out.push (String.ofList (cs.extract i j).toList); i := j
    else if c.isDigit then
      while i < cs.size && (cs[i]!.isAlphanum || cs[i]! == '_' || cs[i]! == '.') do i := i + 1
    else if c == '"' || c == '\'' then
      i := i + 1
      while i < cs.size && cs[i]! != c do i := i + (if cs[i]! == '\\' then 2 else 1)
      i := i + 1
    else
      unless c.isWhitespace do out := out.push c.toString
      i := i + 1
  return out

def attrForbidden : List String :=
  ["alias", "ifunc", "weak", "weakref", "symver"].flatMap fun a => [a, s!"__{a}__"]

/-- The first forbidden construct in the preprocessed unit `pp`, skipping the lines of files under
`skip` (the toolchain, and the facet's own forced declarations). -/
def sourceProblem? (pp : String) (skip : Array String) : Option String := Id.run do
  let mut scan := true
  let mut toks : Array String := #[]
  for l in pp.splitOn "\n" do
    if l.startsWith "# " then
      -- A line marker: `# <line> "<file>" <flags>`.
      let file := ((l.splitOn "\"")[1]?).getD ""
      scan := !(file.startsWith "<") && !skip.any (file.startsWith ·)
      continue
    unless scan do continue
    if l.trimAscii.toString.startsWith "#" then return some s!"the directive `{l.trimAscii}`"
    toks := toks ++ cTokens l
  let mut i := 0
  while i < toks.size do
    let t := toks[i]!
    if t == "asm" || t == "__asm" || t == "__asm__" then return some s!"`{t}`"
    let attr := (t == "__attribute__" || t == "__attribute") ||
      (t == "[" && toks[i+1]? == some "[")
    if attr then
      -- The balanced brackets that follow.
      let mut depth := 0
      let mut j := i + 1
      while j < toks.size do
        let u := toks[j]!
        if u == "(" || u == "[" then depth := depth + 1
        if u == ")" || u == "]" then
          depth := depth - 1
          if depth == 0 then break
        if attrForbidden.contains u then return some s!"the attribute `{u}`"
        j := j + 1
      i := j
    i := i + 1
  return none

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
    -- The reader's report is kept (`read.txt`) for scripts/c-backend.sh, which checks the
    -- examples and the executable roots through this facet, on the same exact artifacts.
    let readOut ← IO.Process.output { cmd := reader.toString, args := readArgs, env }
    IO.FS.writeFile (dir / "read.txt") (readOut.stdout ++ readOut.stderr)
    unless readOut.exitCode == 0 do
      error s!"verified_extern: the C reader rejected `{mod.name}`:\n{readOut.stdout}\
        {readOut.stderr}"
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
            `{this.2.1}`; milestone 1 allows one C unit per module"
    let mut quoteDirs := #[]
    match unit? with
    | none => IO.FS.writeFile cFile "/* no verified C unit */\n"
    | some (_, _, none, source) =>
      -- An inline unit (`inline_c`, recorded by the constructor's flag, not by its file name) has
      -- no file to compare; its quoted includes resolve relative to the module's directory.
      IO.FS.writeFile cFile source
      quoteDirs := #["-iquote", srcDir.toString]
    | some (_, n, some file, source) =>
      -- 4. The recorded bytes are the file's (as asm_extern's `include_asm` guard requires).
      let orig := srcDir / file
      unless ← orig.pathExists do
        error s!"verified_extern: the C unit `{n}` of `{mod.name}` records the file \
          `{file}`, but `{orig}` does not exist; rebuild the module (`lake build {mod.name}`) \
          after restoring it, or fix the unit"
      unless (← IO.FS.readBinFile orig) == source.toUTF8 do
        error s!"verified_extern: the C unit `{n}` of `{mod.name}` differs from its file \
          `{orig}` on disk (its bytes are those recorded when the module was elaborated); rebuild \
          the module (`lake build {mod.name}`) so that `include_c` reads the file again"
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
    -- In the cleared environment (`toolEnv`).
    discard <| runOut lean.cc.toString ccArgs (cwd := some dir)
    -- 6. The symbols.
    if let some p ← objectProblem? mod.name oFile syms then error s!"verified_extern: {p}"
    -- 7. The source scan, on the unit preprocessed with the same flags.
    let ppArgs := ccArgs.map fun a => if a == "-c" then "-E" else if a == "verified_extern.o" then
      "unit.i" else a
    discard <| runOut lean.cc.toString ppArgs (cwd := some dir)
    let skip := #[lean.sysroot.toString ++ "/", declsFile.toString]
    if let some (_, n, _, _) := unit? then
      if let some why := sourceProblem? (← IO.FS.readFile (dir / "unit.i")) skip then
        error s!"verified_extern: the C unit `{n}` of `{mod.name}` uses {why}; a unit may not use \
          assembler labels, `asm`, pragmas, or attributes that alias, weaken or rename symbols"
    let bytes ← IO.FS.readBinFile oFile
    setTrace (.ofHash ((Hash.ofByteArray bytes).mix (Hash.ofString version))
      s!"verified_extern object of {mod.name}, by {version}")
    return oFile

/-! ## Examples

Milestone 1's exit, SipHash-1-3 and FNV-1a on a word; and xorshift64 (`Examples.Xorshift`, imported
by neither executable); and two inline units: doubling (`Examples.Double`) and tripling
(`Examples.InlineInclude`, whose quoted include resolves next to its module). -/

/-- The C files (`.c`, `.h`) under `rel`, traced by their paths relative to the package as well as
their bytes, so that a rename re-elaborates the modules that include them (Lake's `input_dir` traces
the bytes only). -/
def cSources (pkg : Package) (rel : FilePath) : FetchM (Job (Array FilePath)) := Job.async do
  let root := pkg.dir / rel
  let ps ← (← root.walkDir).filterM fun p =>
    return !(← p.isDir) && (p.extension == some "c" || p.extension == some "h")
  let ps := ps.qsort (toString · < toString ·)
  for p in ps do
    let r := (p.toString.dropPrefix (pkg.dir.toString ++ "/")).toString
    addTrace (.ofHash (Hash.ofString r) s!"path {r}")
    -- The raw bytes, as `include_str` reads them and the facet compares them (not `TextFilePath`,
    -- which hashes CRLF as LF).
    addTrace (← computeTrace p)
  return ps

/-- The examples' C units: a change, or a rename, re-elaborates the modules that include them. -/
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
`Reject.InlineNotLiteral`, `Reject.CrossModule`, `Reject.Lvcc`, `Reject.NotScalar`) are elaborated
by the script alone. -/

target reject_sources pkg : Array FilePath := cSources pkg "tests/Reject"

lean_lib CRejectFacet where
  srcDir := "tests"
  roots := #[`Reject.WrongType, `Reject.ExtraGlobal, `Reject.Undefined, `Reject.SecondName,
    `Reject.Data, `Reject.CallsVerified, `Reject.Whitespace, `Reject.Stale, `Reject.Missing,
    `Reject.SetAlias, `Reject.AsmLabel]
  needs := #[reject_sources]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]
