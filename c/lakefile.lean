/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lake
open Lake DSL System

/-! The C backend (PLAN.md, *Components*): `VerifiedExternC`, its reader, the
`verified_extern.o` facet that compiles each module's C unit with clang (the `clang`
level, PLAN.md *Compilers and guarantee levels*), or with the pinned `lean-cc` for a unit whose
bindings select `lvcc` (milestone 1b, *object-built*), the missing-facet diagnosis, the link audit
(`lake run verified_extern_imagecheck EXE`) and the kernel replay
(`lake run verified_extern_replay --image EXE`). The build levels are `asm_extern`'s: a binding is
*object-built* after `lake build`, *image-checked* once its executable passes the image check, and
*replay-checked* once that image passes the replay. At the `clang` level, image-checked means the
link audit and the caller checks only, not that the object's bytes are proved.

**Draft (decision 9 a):** built against stand-ins for the unpublished producers (`StandIn/`). -/

package verified_extern_c where
  leanOptions := #[⟨`autoImplicit, false⟩, ⟨`relaxedAutoImplicit, false⟩,
    ⟨`warningAsError, true⟩]

require verified_extern_core from "../core"

/-- lean-c-frontend at #299 (85c8b06): milestone 16's `include_c` with the freeze (#225),
provenance (#236), the manifest's locator `Included.manifestPath` (#247),
`lean-cfront-embed headers` (#248, both #271), `inline_c` with `Included.source` (#220, #272), and
the predefined-macro set a manifest elaborates under (`Pinned.Manifest.predefines`, the record's
`predefines` digest; #279, #284), and the minimal `<math.h>` (`"minimalMath": true`,
`lean-cfront-embed headers --minimal-math`; #296, #299). The
`verified_extern.o` facet runs this package's `lean-cfront-embed`, as Lake builds it at this
commit, and no other copy; it refuses a workspace whose `LeanCFrontend` is at another commit
(`frontendRev`, which must be this one). -/
require LeanCFrontend from git
  "https://github.com/kim-em/lean-c-frontend" @ "85c8b066b3598ca96f402f91e8918f3017924bf5"

/-- The commit of lean-c-frontend that the `require` above pins (the same text: scripts/c-backend.sh
checks that they agree). A consumer's workspace may resolve `LeanCFrontend` to another commit (Lake
keeps the first requirement of a package name it meets, which may be the consumer's own); the
facet, `cRecords` and the units check refuse it (`frontendEmbedExe`). -/
def frontendRev : String := "85c8b066b3598ca96f402f91e8918f3017924bf5"

/-- STAND-INS for `lean-c-frontend` milestone 16 and `lean-ffi-proofs` milestone 1. -/
lean_lib StandIn where
  globs := #[.submodules `StandIn]

-- The native facets of `VerifiedExternC`'s modules: Lake's C object, returned by a facet that also
-- diagnoses a library that omits `verified_extern.o` (*The missing-facet diagnosis*, below).
module_data verified_extern.facetcheck : FilePath
module_data verified_extern.facetcheck.export : FilePath

@[default_target] lean_lib VerifiedExternC where
  roots := #[`VerifiedExternC]
  globs := #[.andSubmodules `VerifiedExternC]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then `module.verified_extern.facetcheck.export
      else `module.verified_extern.facetcheck]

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
1. refuses a compiler other than the toolchain's own clang (Lake's C compiler not `bin/clang` under
   the Lean sysroot), and any compiler-affecting variable in Lake's environment (`compilerEnvSet?`,
   which covers the Lean-generated callers that Lake compiles); records `clang --version` in its
   trace;
2. in `--no-build` mode, fails before touching its outputs (it is evidence only for the build that
   runs it, so it is never up to date);
3. runs the C reader (`verified_extern_c_read`) on `M` and requires it to succeed; then
   `verified_extern_c_units` lists the C bindings whose manifests `M` holds, each checked again by
   the reader's check, with their C unit. Both import `M` and its imports from the exact
   artifacts Lake fetched for this build (`setup.json`, below);
4. checks the unit against lean-c-frontend's pinned environment (`verified_extern_c_units
   --lean-file`, with the frontend's own code at the commit this package requires): its manifest,
   found through the unit's locator (`Included.manifestPath`) in `M`'s Lake package, exists, is not
   a symbolic link, gives the dialect `gnu17` (`pinnedFlags`) and the target `x86_64-linux` (a
   machine root, such as `usr`, bound by `M.local.json` or a roots file, is a root like the others:
   the record pins each file read through it, which ties the record to this host's headers), and
   is the manifest the unit's record was made with; the record is the expected
   record checked in beside it (`M.records/…`, or `M.inline-records/…` for `inline_c`); the replay of
   that record against the disk observes it again (every lookup, misses included, every read's
   SHA-256, every query); the pinned frontend elaborates the unit again (from the disk, or from
   `Included.source` for `inline_c`) against that record, and its own freeze of the result
   (`freezeLit`) is the unit constant's value exactly, so the elaborated program the proofs are about
   is the one these bytes give; for `include_c` the unit's bytes are the record's first read; no
   two roots are one directory, and every file is read through the innermost root that holds it
   (so clang's prefix maps give it the frontend's name); every name an `#include` or
   `__has_include` looks for is a plain relative path; no file the unit reads names a query clang
   answers itself (`__has_attribute`, `__COUNTER__`, …: `clangOnlyIdentifier`); and lean-c-frontend's
   own command line for a host clang gives the macro flags (`frontendMacroArgs`: `-undef`, its
   predefined macros, the manifest's macros); the manifest rejects `bit-field-type` (GCC's types
   of bit-fields, which the frontend gives them and clang does not), and no bit-field of the
   program has a type wider than `int` and a narrower width (`wideBitField?`). Then the facet writes the frontend's own headers with the pinned
   `lean-cfront-embed headers --out` (this package's dependency, as Lake builds it, and no other
   copy: `frontendEmbedExe`) into a directory of this run, and requires each file's SHA-256 to be
   the one it printed and every read of `frontend/…` in the record to have that digest, then
   publishes the directory at a path the digests give (`objects/<module>/frontend/<digest>`,
   checked again), since the snapshot's line markers name it;
5. preprocesses the unit's bytes (`clang -E`, from standard input, run in the directory of the
   unit's logical name on the disk, so quoted includes resolve as they did for the frontend) with
   the manifest's flags (`manifestFlags`: `-nostdinc`, the search list in order, `-I` for a user
   root, `-isystem` for a system root and for `frontend`, the headers just written; the frontend's
   macros and its features header; `__FILE__` mapped to the logical names), requires the files
   clang read to be exactly the files the record pins, with the same SHA-256 (`readsProblem?`),
   and clang's preprocessed unit to be the frontend's (`verified_extern_c_units --same-tokens`,
   one check of both texts): the same preprocessing tokens; no pragma in either but the inert ones
   of the toolchain's and the frontend's headers (`inertPragma`: so no `STDC FENV_ACCESS`, `pack`,
   …), no `_Pragma` left, no universal character name or other character outside ASCII outside a
   literal, and no builtin but those both compilers evaluate alike (`clangBuiltins`); clang's
   predefined macros under exactly these flags (`clang -dM -E` on an empty unit, and the expansion
   of the macros `-dM` does not list, `unlistedMacros`) are lean-c-frontend's predefined-macro set
   for the manifest (`Pinned.Manifest.predefines`, lean-c-frontend#279, whose SHA-256 the record
   keeps), beside the definitions of the frontend's features header (`checkMacros`,
   `verified_extern_c_units --same-macros`); and clang's AST of the unit declares no builtin's name
   and has no label of one (`unitReservedDecls`);
   preprocesses EmitC's declaration of each bound symbol apart (`preprocessApart`), and compiles
   the declarations' output followed by the unit's, byte for byte, as one snapshot (`-x cpp-output`, `-Wmissing-prototypes -Werror`) with the toolchain's clang at the
   pinned flags, in a cleared environment (`toolEnv`): a definition of another type, or of a
   symbol with no declaration, fails the build. For an `lvcc` unit, clang only checks that snapshot
   (`-fsyntax-only`), and the pinned `lean-cc` compiles the unit and writes its AST record, which
   `lean-cc --check-ast-record` must accept for the object (*The `lvcc` compiler*, below);
6. reads the object's symbol table from the ELF file itself (`readElf`) and requires (PLAN.md,
   *Every entry into the C units is admitted*): every global or undefined name is a C identifier;
   the global definitions are exactly the verified symbols, each once, a strong `FUNC` in an
   executable `.text` or `.text.*` section, with no other symbol at its section and address; no
   startup or shutdown section (`.init_array`, `.ctors`, …); and no undefined reference to a
   verified prefix (milestone 1's units call no verified symbol; the full link audit is later);
7. scans that snapshot (`sourceProblem?`), and the raw bytes of the unit and of every header clang
   read (`lexProblem?`), at two levels: a system header's (the toolchain's, the frontend's, or one
   read through a system root only) with, of the directives, line directives only refused, and
   non-ASCII text admitted in comments; every other file's strictly. No file is skipped: no line
   directive (so clang's line markers say which file each line came from, `markerProblem?`), no
   `asm` (so no assembler label), no pragma (but an inert one, `inertPragma`, on a system header's
   line), no source-location builtin, and no attribute that aliases, weakens or renames a symbol
   or runs code at startup;
8. writes the record `unit.json`: the object's SHA-256, its verified symbols, the unit's identity
   hash (`UnitRecord.hash`, under the key `sourceHash`), its logical name, manifest and expected
   record, and the compiler; for `lvcc`, also the pin, the AST record and the digests of the record, of its unit
   and of its proof identity.

Milestone 1 allows one unit per module (Lake's `nativeFacets` gives one file per facet). A module
with no C binding gets an empty object. Nothing is cached as evidence: the record (step 8 below)
describes the object of this build only.

A consumer declares the facet, adds it to its library's native facets, and makes the replay of its
manifests' expected records an input of its modules, as lean-c-frontend's lakefile pattern does
(docs/INTERFACE.md upstream, *Rebuilds*): a target whose trace is what `lean-cfront-embed check`
prints, in the library's `extraDepTargets`. Lake tracks the Lean files, not the C files, so without
it, editing only a C file (or adding a header earlier in the search list) would not re-elaborate the
module, and the facet would refuse the unit's record as one that no longer holds on the disk.
`cRecords` (below) is that target:

```
module_data verified_extern.o : FilePath

target my_c_records pkg : Unit := cRecords pkg #["MyLib/c.json"]  -- the library's manifests

lean_lib MyLib where
  extraDepTargets := #[`my_c_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]
```

(`cRecords` is this lakefile's; a consumer copies it, or writes the upstream pattern.) Every package's, library's and executable's `moreLeancArgs` in the
workspace must be in `leancAllowlist`, and their `weakLeancArgs` empty. An executable whose root
module has C bindings lists the facet in its own `nativeFacets` in the same way. A library or
executable that omits it fails at the link, before the linker runs, with these lines
(*The missing-facet diagnosis*). The facet writes, beside the object, the record `unit.json` that
the image check reads: the object's SHA-256, its verified symbols, and the identity hash of the
unit it compiled.
-/

/-- The pinned clang flags of the `clang` level, after the manifest's (`manifestFlags`). The dialect
is GNU C17 (`-std=gnu17`), which every unit's manifest must give (`verified_extern_c_units`), the
extern C profile's: the toolchain's `lean.h` is not strictly conforming C (`LEAN_CASSERT(…);` leaves a `;`
at file scope), and GNU C17 is lean-c-frontend's dialect for it and `lean-cc`'s default. GNU modes
make `asm` a keyword (the scan refuses it in every spelling), predefine `linux` and `unix` as
macros (`lvccSnapshotProblem?`), and disable trigraphs (`lexProblem?` still refuses them). -/
def pinnedFlags : Array String := #["-O2", "-fPIC", "-std=gnu17"]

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

/-- Variables that change what a C compiler or linker does without appearing in Lake's argument
lists (as asm_extern's `compilerEnvVars`), or which compiler or Lean installation Lake selects.
Lake's own facets compile the Lean-generated callers with the inherited environment, so the facet
refuses the whole build if any of these, or any `CCC_*` variable, is set; its own clang runs in a
cleared environment besides (`toolEnv`). -/
def compilerEnvVars : Array String :=
  #["LEAN_CC", "LEAN_AR", "LAKE_OVERRIDE_LEAN", "CPATH", "C_INCLUDE_PATH", "CPLUS_INCLUDE_PATH",
    "OBJC_INCLUDE_PATH", "OBJCPLUS_INCLUDE_PATH", "COMPILER_PATH", "GCC_EXEC_PREFIX",
    "LIBRARY_PATH", "SDKROOT", "SOURCE_DATE_EPOCH", "DEPENDENCIES_OUTPUT",
    "SUNPRO_DEPENDENCIES", "TMPDIR_FOR_CLANG"]

/-- The options allowed in the `moreLeancArgs` of a package, library or executable, as
asm_extern's `leancAllowlist`; `weakLeancArgs` must be empty. Lake compiles the Lean-generated
callers with these, so anything else (a `-D`, a forced include, an ABI option) could make the
callers disagree with the configuration the C unit is checked in. -/
def leancAllowlist : Array String :=
  #["-O0", "-O1", "-O2", "-O3", "-Os", "-g", "-g0", "-fomit-frame-pointer",
    "-fno-omit-frame-pointer"]

/-- The first C flag outside `leancAllowlist` in the workspace: the `moreLeancArgs` and
`weakLeancArgs` of every package, and of every library and executable of every package. Any of
their modules can call a binding, and Lake compiles each module's Lean-generated C with its own
target's flags, so checking only the unit's library would miss a caller (an executable's `-D` can
rename the symbol its C calls). Checking the whole workspace is the simplest sound rule: it needs no
knowledge of which target links which module.

One exception: this package's must-fail fixture library `CRejectFlags` is checked only by the
facets of its own modules. Its flags reach only its own modules' C, and nothing imports them. -/
def callerFlagProblem? (mod : Module) : FetchM (Option String) := do
  let mut sources := #[]
  for pkg in (← getWorkspace).packages do
    sources := sources.push ("package", pkg.baseName, pkg.moreLeancArgs, pkg.weakLeancArgs)
    for lib in pkg.leanLibs do
      let fixture := pkg.baseName == `verified_extern_c && lib.name == `CRejectFlags
      if fixture && !(mod.pkg.baseName == `verified_extern_c && mod.lib.name == `CRejectFlags) then
        continue
      sources := sources.push ("library", lib.name, lib.config.moreLeancArgs,
        lib.config.weakLeancArgs)
    for exe in pkg.leanExes do
      sources := sources.push ("executable", exe.name, exe.config.moreLeancArgs,
        exe.config.weakLeancArgs)
  for (kind, name, more, weak) in sources do
    if let some a := more.find? (!leancAllowlist.contains ·) then
      return some s!"the C compiler option `{a}` is not allowed ({kind} `{name}` has it in \
        `moreLeancArgs`; allowed: {" ".intercalate leancAllowlist.toList})"
    unless weak.isEmpty do
      return some s!"`weakLeancArgs` must be empty ({kind} `{name}` has \
        `{" ".intercalate weak.toList}`)"
  return none

/-- The first compiler-affecting variable set in Lake's environment (`compilerEnvVars`, `CCC_*`),
with its value. The environment is listed by `env -0`, since Lean has no call that lists it. -/
def compilerEnvSet? : IO (Option (String × String)) := do
  for v in compilerEnvVars do
    if let some x ← IO.getEnv v then return some (v, x)
  let out ← IO.Process.output { cmd := "env", args := #["-0"] }
  unless out.exitCode == 0 do throw <| IO.userError "verified_extern: `env -0` failed"
  for kv in out.stdout.splitOn "\x00" do
    if kv.startsWith "CCC_" then
      let k := (kv.splitOn "=").head!
      return some (k, (kv.drop (k.length + 1)).toString)
  return none

/-- Run a command in the cleared environment (`toolEnv`) and return its standard output, failing
the job otherwise. -/
def runOut (cmd : String) (args : Array String) (cwd : Option FilePath := none) : JobM String := do
  let out ← IO.Process.output { cmd, args, cwd, env := toolEnv, inheritEnv := false }
  unless out.exitCode == 0 do
    error s!"verified_extern: `{cmd} {" ".intercalate args.toList}` failed:\n{out.stderr}"
  return out.stdout

/-- SHA-256 of a file, by `sha256sum`. -/
def sha256File (f : FilePath) : IO String := do
  let out ← IO.Process.output { cmd := "sha256sum", args := #[f.toString] }
  unless out.exitCode == 0 do throw <| IO.userError s!"verified_extern: sha256sum {f} failed"
  return (out.stdout.splitOn " ").headD ""

/-- SHA-256 digests of `files`, by `sha256sum`, in batches. -/
def sha256Files (files : Array String) : IO (Array String) := do
  let mut out := #[]
  for i in [0:(files.size + 255) / 256] do
    let chunk := files.extract (256 * i) (256 * i + 256)
    let r ← IO.Process.output { cmd := "sha256sum", args := chunk }
    unless r.exitCode == 0 do
      throw <| IO.userError s!"verified_extern: sha256sum failed: {r.stderr}"
    let lines := (r.stdout.splitOn "\n").filter (· ≠ "")
    unless lines.length == chunk.size do throw <| IO.userError "verified_extern: sha256sum output"
    out := out ++ (lines.map fun l => (l.splitOn " ").headD "").toArray
  return out

/-- The schema of the facet's record of a module's object (`unit.json`). -/
def unitSchema : String := "verified_extern.c.unit-3"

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

/-- Whether `e` is `lean-cc`'s text anchor `anchor` (a `LOCAL` `NOTYPE` symbol at offset 0 of
the section `.text`), which an `lvcc` object has at the address of its first function. -/
def isLeanCcAnchor (secs : Array ElfSec) (anchor : String) (e : ElfSym) : Bool :=
  e.name == anchor && e.bind == 0 && e.type == 0 && e.value == 0 &&
    (secs[e.shndx]?.map (·.name) == some ".text")

/-- The problems of the object `o` of `mod`'s unit, whose verified symbols are `syms`
(step 6); for an `lvcc` object, `anchor?` is `lean-cc`'s text anchor for the record's unit tag
(`lvccTextAnchor`), the one second name it may have. -/
def objectProblem? (mod : Lean.Name) (o : FilePath) (syms : Array String)
    (anchor? : Option String := none) : IO (Option String) := do
  let (secs, entries) ← match readElf (← IO.FS.readBinFile o) with
    | .ok r => pure r
    | .error e => return some s!"the object of `{mod}` is malformed: {e}"
  let unit := s!"the C unit of `{mod}`"
  -- No entry the loader runs by itself (PLAN.md, *Every entry into the C units is admitted*).
  for sec in secs do
    let startup := [".init_array", ".fini_array", ".preinit_array", ".ctors", ".dtors"].any
      fun p => sec.name == p || sec.name.startsWith (p ++ ".")
    if startup || sec.name == ".init" || sec.name == ".fini" || [14, 15, 16].contains sec.type then
      return some s!"{unit} has the section `{sec.name}`, whose entries run at startup or \
        shutdown; a unit may not have them"
  if let some anchor := anchor? then
    let anchors := entries.filter (·.name.startsWith "__vcc_text.")
    unless anchors.size ≤ 1 && anchors.all (isLeanCcAnchor secs anchor) do
      return some s!"{unit} has the text labels {anchors.toList.map (·.name)}; lean-cc writes one, \
        `{anchor}`, at offset 0 of `.text`"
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
      if e.name != s && e.type != 3 && e.shndx == d.shndx && e.value == d.value &&
          !(anchor?.any (isLeanCcAnchor secs · e)) then
        return some s!"{unit} has the symbol `{e.name}` at the address of `{s}`; a verified \
          symbol may have no second name"
  return none

/-! ### The source scan

The unit is preprocessed once (`clang -E`), and that snapshot is what the facet scans and compiles
(`-x cpp-output`), so that macros and token pasting cannot hide a construct, and no header can
change in between. The scan covers every line of the snapshot, whichever file it comes from (a
system header's lines may also be inert pragmas): no `asm` (an assembler label renames a declaration, so a function never
checked against EmitC's declaration could take the bound name; top-level `asm` can define or rename
symbols; in every spelling, `asm`, a keyword in the pinned GNU dialect, `__asm` and `__asm__`), no `#pragma` (`weak`, `redefine_extname`), and no attribute (`__attribute__((…))` or
`[[…]]`) named `alias`, `ifunc`, `weak`, `weakref`, `symver`, `constructor` or `destructor`. With no
assembler label, the name of every function is its C identifier, which the forced declarations check
against EmitC's prototype.

Which file a line comes from is read from clang's line markers. A `#line` directive (or its
`# <n> "file"` form) writes such a marker with any file name, so the unit's own bytes and every
header, as clang's dependency list names them physically, must be source the scan reads as clang
does, with no such directive (`lexProblem?`); and every marker must name a file of that list, in a
real include structure (`markerProblem?`). -/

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

/-- The source-location builtins (`__builtin_FILE` and the like). -/
def locationBuiltins : List String :=
  ["__builtin_FILE", "__builtin_FILE_NAME", "__builtin_LINE", "__builtin_COLUMN",
    "__builtin_FUNCTION", "__builtin_FUNCSIG", "__builtin_source_location"]

/-- The forbidden attribute names, in both spellings. -/
def attrForbidden : List String :=
  ["alias", "ifunc", "weak", "weakref", "symver", "constructor", "destructor"].flatMap
    fun a => [a, s!"__{a}__"]

/-- The names of the attributes in the tokens `ts` from position `i`, just past `__attribute__` or
at the first `[` of `[[`: the identifier that begins each comma-separated item of the outer list
(after `ns::` for a scoped `[[ns::name]]`), not the arguments; and the position past the list. -/
def attrNames (ts : Array String) (i : Nat) : Array String × Nat := Id.run do
  -- `__attribute__((…))` opens two levels and `[[…]]` two; items are at depth 2.
  let mut depth := 0
  let mut j := i
  let mut names := #[]
  let mut itemStart := false
  while j < ts.size do
    let u := ts[j]!
    if u == "(" || u == "[" then
      depth := depth + 1
      if depth == 2 then itemStart := true
    else if u == ")" || u == "]" then
      if depth == 0 then break
      depth := depth - 1
      if depth == 0 then return (names, j + 1)
    else if depth == 2 && u == "," then itemStart := true
    else if depth == 2 && itemStart then
      itemStart := false
      if ts[j+1]? == some ":" && ts[j+2]? == some ":" then
        if let some n := ts[j+3]? then names := names.push n
        j := j + 3
      else names := names.push u
    j := j + 1
  return (names, j)

/-- The file names of the line markers of the preprocessed unit `pp`. -/
def markerFiles (pp : String) : Array String :=
  (pp.splitOn "\n").toArray.filterMap fun l =>
    if l.startsWith "# " then (l.splitOn "\"")[1]? else none

/-- The parts of the line marker `l` (`# <line> "<file>" <flags>`, as `clang -E` writes them): its
file name and its flags, or none if `l` is not one in that form (a file name with a backslash, which
would be an escape, or flags other than increasing ones of `1`, `2`, `3` and `4`, included). -/
def parseMarker? (l : String) : Option (String × List Nat) := Id.run do
  let cs := l.toList.toArray
  unless cs[0]? == some '#' && cs[1]? == some ' ' do return none
  let mut i := 2
  while i < cs.size && cs[i]!.isDigit do i := i + 1
  unless i > 2 && cs[i]? == some ' ' && cs[i+1]? == some '"' do return none
  i := i + 2
  let start := i
  while i < cs.size && cs[i]! != '"' do
    if cs[i]! == '\\' then return none
    i := i + 1
  unless cs[i]? == some '"' do return none
  let name := String.ofList (cs.extract start i).toList
  let ws := (String.ofList (cs.extract (i + 1) cs.size).toList |>.splitOn " ").filter (· != "")
  let mut flags : List Nat := []
  for w in ws do
    let some f := w.toNat? | return none
    unless f ≥ 1 && f ≤ 4 && flags.all (· < f) do return none
    flags := flags ++ [f]
  return some (name, flags)

/-- Why the line markers of one preprocessing pass `pp` (the facet's declarations' or the unit's,
each a `clang -E` output of its own) do not describe a real include structure of files clang read,
if they do not. `system` gives, for each file name a marker may give other than `<built-in>` and
`<command line>`, whether it is a system header (a file of the toolchain or the frontend, or one the
record read through a system root, `"system": true`, the C library's machine root among them: and
no other file, the unit, the declarations and every file of a user root being user files). Each
marker:
- is `# <line> "<file>" <flags>` (`parseMarker?`);
- names a file clang read (`system` has it), or `<built-in>` or `<command line>`;
- gives the system-header flag `3` only to a system header: a user file never has it, so a
  `#pragma GCC system_header` or `_Pragma("GCC system_header")` (from a system header's macro
  expanded in a user file) cannot give a user file system status;
- enters a file only with the flag `1`, which pushes it, and leaves one only with `2`, which pops
  back to the file that included it (the marker's file must be the one now on top); a marker with
  neither stays in the file on top. The first marker, with no flag, is the pass's main file, which
  is the only one left at the end.
**Why this makes a missed directive harmless.** A `#line` or GNU line marker that the raw scan
(`lexProblem?`) misses in a system root's header is a directive clang obeys; if it named another
file, that file would either be a user file, given the flag `3` by clang because the directive is
in a system header (refused here), or with a flag `1` or `2` that must match the include stack
(refused unless balanced); or a system header, whose lines `sourceProblem?` scans at the same
level as the header the directive is in. No file's lines are skipped, so a system header's lines
passing for another system header's (a balanced pair of a pushing and a popping marker around them)
gain nothing, and a user file's lines pass for a system header's only through such a directive in
the user file itself, which the strict scan (every directive but the known ones) refuses. -/
def markerProblem? (pp : String) (system : Array (String × Bool)) : Option String := Id.run do
  let mut stack : Array String := #[]
  for l in pp.splitOn "\n" do
    unless l.startsWith "#" do continue
    unless l.startsWith "# " do continue
    let some (f, flags) := parseMarker? l
      | return some s!"the line marker `{l.take 200}`, which is not in clang's form"
    let builtin := f == "<built-in>" || f == "<command line>"
    let sys? : Option Bool := if builtin then some true else (system.find? (·.1 == f)).map (·.2)
    let some sys := sys?
      | return some s!"a line marker for `{f}`, which is not a file clang read"
    if flags.contains 3 && !sys then
      return some s!"the line marker `{l.take 200}`, which gives `{f}`, a user file, the status \
        of a system header"
    if stack.isEmpty then
      unless flags.isEmpty do
        return some s!"the first line marker `{l.take 200}`, which is not the main file's"
      stack := #[f]
    else if flags.contains 1 then
      if flags.contains 2 then return some s!"the line marker `{l.take 200}`, which both enters and \
        leaves a file"
      stack := stack.push f
    else if flags.contains 2 then
      unless stack.size ≥ 2 do
        return some s!"the line marker `{l.take 200}`, which leaves the main file"
      stack := stack.pop
      unless stack.back? == some f do
        return some s!"the line marker `{l.take 200}`, which returns to `{f}`, not to the file \
          that included the one it leaves"
    else
      unless stack.back? == some f do
        return some s!"the line marker `{l.take 200}`, which names `{f}` inside \
          `{stack.back?.getD ""}` without entering it"
  unless stack.size ≤ 1 do
    return some s!"line markers that leave `{stack.back?.getD ""}` open at the end"
  return none

/-- The pragmas that change nothing either compiler does with the program (`once`, `GCC`/`clang`
`diagnostic push`, `pop`, `ignored "-W…"`, `clang deprecated(<macro>)`): the units check's
`VerifiedExternC.Units.inertPragma`, which drops them from both preprocessed texts, word for word
(a lakefile imports no module of its package; scripts/c-backend.sh checks that they agree). Here,
on the snapshot lines of a system header (`sourceProblem?`), the only directives admitted. -/
def inertPragma (ts : Array String) : Bool :=
  match ts.toList with
  | ["once"] => true
  | [c, "diagnostic", "push"] | [c, "diagnostic", "pop"] => c == "GCC" || c == "clang"
  | [c, "diagnostic", "ignored", opt] =>
    (c == "GCC" || c == "clang") && opt.length ≥ 4 && opt.startsWith "\"-W" &&
      opt.endsWith "\"" &&
      ((opt.toList.drop 1).dropLast).all fun ch => ch.isAlphanum || ch == '-' || ch == '='
  | ["clang", "deprecated", "(", m, ")"] => m.all fun ch => ch.isAlphanum || ch == '_'
  | _ => false

/-- The first forbidden construct in the preprocessed unit `pp`. Every line is scanned; `files`
says, for the file name of each marker other than `<built-in>`, `<command line>` (system level)
and `<stdin>` (the unit, user level), whether it is a system header (system level: the toolchain's,
the frontend's, or one read through a system root only) or a user file; a marker for a file it does
not know is a problem. The two levels differ in one thing: a line of a system header may be an
inert pragma (`inertPragma`, tokens split at spaces, so a pragma spelled otherwise is refused), a
user file's line may be no directive at all. -/
def sourceProblem? (pp : String) (files : Array (String × Bool)) : Option String := Id.run do
  let mut sys := false
  let mut toks : Array String := #[]
  for l in pp.splitOn "\n" do
    if l.startsWith "# " then
      -- A line marker: `# <line> "<file>" <flags>`.
      let file := ((l.splitOn "\"")[1]?).getD ""
      let builtin := file == "<built-in>" || file == "<command line>"
      sys ← if builtin then pure true else if file == "<stdin>" then pure false else
        match files.find? (·.1 == file) with
        | some (_, b) => pure b
        | none => return some s!"a line marker for `{file}`, which is not a file clang read"
      continue
    let t := l.trimAscii.toString
    if t.startsWith "#" then
      let words := ((t.drop 1).toString.splitOn " ").filter (· != "")
      let inert := match words with
        | "pragma" :: rest => inertPragma rest.toArray
        | _ => false
      unless sys && inert do return some s!"the directive `{t}`"
      continue
    toks := toks ++ cTokens l
  let mut i := 0
  while i < toks.size do
    let t := toks[i]!
    if t == "asm" || t == "__asm" || t == "__asm__" then return some s!"`{t}`"
    -- Source-location builtins: the snapshot re-read by the compile step cannot keep their
    -- original values (a column after macro expansion, the file read from standard input).
    if locationBuiltins.contains t then return some s!"the source-location builtin `{t}`"
    let gnu := t == "__attribute__" || t == "__attribute"
    if gnu || (t == "[" && toks[i+1]? == some "[") then
      let (names, j) := attrNames toks (if gnu then i + 1 else i)
      if let some n := names.find? attrForbidden.contains then
        return some s!"the attribute `{n}`"
      i := j
    else
      i := i + 1
  return none

/-- The directives `lexProblem?` admits: those whose effect the scan understands. -/
def knownDirectives : List String :=
  ["include", "define", "undef", "if", "ifdef", "ifndef", "elif", "else", "endif", "error",
    "warning"]

/-- The source `src` with its lines spliced as clang splices them (translation phase 2): a
backslash, then any spaces, tabs, vertical tabs and form feeds, then a newline, is removed. Clang
takes the whitespace too, and says so (`-Wbackslash-newline-escape`) only outside system headers,
so a scan that removed only a backslash right before a newline could miss a directive split
across such a splice in a system root's header (`#li\ ` and `ne` on the next line is `#line`).
`VerifiedExternC.Units.spliceLines`, which the raw query scan uses, is this definition, word for
word (a lakefile imports no module of its package; scripts/c-backend.sh checks that they agree). -/
def spliceLines (src : String) : String := Id.run do
  let cs := src.toList.toArray
  let mut out := ""
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '\\' then
      let mut j := i + 1
      while j < cs.size && (cs[j]! == ' ' || cs[j]! == '\t' || cs[j]! == '\x0b' ||
          cs[j]! == '\x0c') do
        j := j + 1
      if cs[j]? == some '\n' then
        i := j + 1
        continue
    out := out.push c
    i := i + 1
  return out

/-- Why the C source `src` is not one the scan reads exactly as clang does, if it is not. The scan
is a stand-in for the frontend's elaborated AST, so it does not follow every lexical corner of C; it
refuses what it cannot follow instead (fail closed):
- any byte outside printable ASCII, tab, newline, vertical tab and form feed (so no byte-order mark,
  no carriage return, which clang also reads as a line end, and no non-ASCII text, even in
  comments);
- trigraphs (`??=`, `??/`, …), in the raw source, even in comments and strings: the pinned
  `-std=gnu17` disables them (clang warns, and `-Werror` refuses, outside comments), but a
  strictly conforming dialect would read them, so the scan refuses them whatever the dialect; and
  the digraph `%:`, another spelling of `#`, in the spliced source;
- a directive (a line whose first token, after line splicing as clang splices (`spliceLines`) and
  after comments, is `#`) other than an empty one or one of `knownDirectives`: so no `#line`, no
  `# <digits>`, no `#include_next`, `#ident` or `#assert`, and no `#pragma` (not even `once`: a
  pragma may mean one thing to clang and another to lean-c-frontend, `STDC FENV_ACCESS` to the
  frontend's AST and nothing to clang's code);
- the pragma operators `_Pragma` and `__pragma`, as whole identifiers, anywhere (in comments and
  literals too, so conservatively).
A backslash that is followed by spaces and then a newline makes clang warn, which `-Werror` turns
into an error, outside system headers; the scan splices it as clang does in either case.

For a header of a system root (`system`: the C library's, such as glibc's `sys/cdefs.h`, which
spells `_Pragma` in macros and uses `#include_next`), the scan keeps every lexical refusal (the
characters, trigraphs, the digraph `%:`, lines spliced as clang splices them), so that it reads
lines and directives as clang does, and of the directives refuses only those that could make
clang's line markers lie about which file a line came from: a line directive (`#line`,
`# <digits>`), so that `markerProblem?` and `sourceProblem?` read the snapshot's lines as coming
from the files they did come from. What clang reads as whitespace or a line end is then exactly
the scan's: space, tab, vertical tab, form feed, newline, and a backslash-newline splice with
spaces before the newline. NUL (whitespace to clang, quietly in a system header), a carriage
return (a line end), other control characters and trigraphs (`??/` is a splice where trigraphs
are on; off at the pinned `-std=gnu17`) are refused, and so is a non-ASCII character (a Unicode
space, a byte-order mark) outside a comment: in a comment (`lean.h` has `⟨` and `⟩` in one) it is
neither whitespace nor a line end to the scan's comment, which ends only at an ASCII `*/` or line
end, and the header is valid UTF-8 (the facet refuses one that is not). The C library's headers
that lean-ffi-proofs' profile reads have none of these (glibc 2.34 here, 2.39 on Ubuntu 24.04);
the Lean toolchain's and the frontend's headers are read at this level too. The rest is checked
after preprocessing: a pragma (from `#pragma` or `_Pragma`) is a directive line of the snapshot,
which `sourceProblem?` refuses unless it is an inert one on a system header's line, and in either preprocessed text, which `--same-tokens` refuses unless it is inert; so is
an unknown directive clang prints (`#ident`); an `#include_next` is a read, pinned by the record
and compared with clang's dependency list. -/
def lexProblem? (src : String) (system : Bool := false) : Option String := Id.run do
  let outsideComment (c : Char) : String :=
    s!"the character U+{String.ofList (Nat.toDigits 16 c.toNat)}, outside printable ASCII, \
      outside a comment"
  let spliced := spliceLines src
  -- The bytes clang reads as whitespace or a line end beyond the scan's own (NUL, a carriage
  -- return, other control characters, Unicode spaces, a byte-order mark), and trigraphs: refused
  -- in every file the scan reads, a system root's headers included, so that its view of lines and
  -- directives is clang's. At the system level a non-ASCII character is admitted in a comment
  -- only (`lean.h` has one), which the scan below checks: it is not whitespace or a line end
  -- there, a comment ends only at an ASCII `*/` or line end, and the text is valid UTF-8 (the
  -- facet refuses a header that is not), so no byte sequence can end a comment early.
  for c in src.toList do
    unless (system && c.toNat ≥ 0x80) || (c.toNat ≥ 0x20 && c.toNat < 0x7f) || c == '\t' ||
        c == '\n' || c == '\x0b' || c == '\x0c' do
      return some s!"the character U+{String.ofList (Nat.toDigits 16 c.toNat)}, outside \
        printable ASCII"
  for t in ["??=", "??(", "??/", "??)", "??'", "??<", "??!", "??>", "??-"] do
    if (src.splitOn t).length > 1 then return some s!"the trigraph `{t}`"
  -- Clang splices lines before it reads digraphs, so `%` and `:` can be split by `\` and a newline.
  if (spliced.splitOn "%:").length > 1 then return some "the digraph `%:`"
  unless system do
    -- Every maximal run of identifier characters, in comments and literals too.
    let words := (spliced.split (fun c => !(c.isAlphanum || c == '_' || c == '$'))).toList
    if let some op := words.find? (fun w => w.toString == "_Pragma" || w.toString == "__pragma") then
      return some s!"the pragma operator `{op}`"
  let cs := spliced.toList.toArray
  let mut i := 0
  let mut atStart := true
  while i < cs.size do
    let c := cs[i]!
    if c == '\n' then
      atStart := true; i := i + 1
    else if c == ' ' || c == '\t' || c == '\x0b' || c == '\x0c' then i := i + 1
    else if c == '/' && cs[i+1]? == some '*' then
      -- A comment that spans a line end leaves the next token at the start of a line, for this
      -- check (conservatively).
      i := i + 2
      while i < cs.size && !(cs[i]! == '*' && cs[i+1]? == some '/') do
        if cs[i]! == '\n' then atStart := true
        i := i + 1
      i := i + 2
    else if c == '/' && cs[i+1]? == some '/' then
      while i < cs.size && cs[i]! != '\n' do i := i + 1
    else if c == '#' && atStart then
      -- The directive's name, after spaces and comments on the same line.
      let mut k := i + 1
      let mut go := true
      while go && k < cs.size do
        if cs[k]! == ' ' || cs[k]! == '\t' || cs[k]! == '\x0b' || cs[k]! == '\x0c' then k := k + 1
        else if cs[k]! == '/' && cs[k+1]? == some '*' then
          k := k + 2
          while k < cs.size && !(cs[k]! == '*' && cs[k+1]? == some '/') do
            if cs[k]! == '\n' then return some "a comment across a line end in a directive"
            k := k + 1
          k := k + 2
        else go := false
      let mut j := k
      while j < cs.size && (cs[j]!.isAlphanum || cs[j]! == '_') do j := j + 1
      let name := String.ofList (cs.extract k j).toList
      let empty := name.isEmpty && (k ≥ cs.size || cs[k]! == '\n' ||
        (cs[k]! == '/' && cs[k+1]? == some '/'))
      let lineDirective := name == "line" || name.startsWith "0" || name.startsWith "1" ||
        name.startsWith "2" || name.startsWith "3" || name.startsWith "4" ||
        name.startsWith "5" || name.startsWith "6" || name.startsWith "7" ||
        name.startsWith "8" || name.startsWith "9"
      unless empty || (if system then !lineDirective && !name.isEmpty else
          knownDirectives.contains name) do
        return some s!"the directive `#{if name.isEmpty then "…" else name}`"
      atStart := false; i := j
      -- The header name of an `#include` or `#include_next`, one token for clang (C17 6.4.7):
      -- `<…>` or `"…"`, in which `'`, `"`, `\` and `//` are plain characters. It ends at its
      -- closing delimiter or, unterminated, before the line end.
      if name == "include" || name == "include_next" then
        while i < cs.size && (cs[i]! == ' ' || cs[i]! == '\t' || cs[i]! == '\x0b' ||
            cs[i]! == '\x0c') do
          i := i + 1
        if let some opener := cs[i]? then
          if opener == '<' || opener == '"' then
            let close := if opener == '<' then '>' else '"'
            i := i + 1
            while i < cs.size && cs[i]! != close && cs[i]! != '\n' do
              if cs[i]!.toNat ≥ 0x80 then return some (outsideComment cs[i]!)
              i := i + 1
            if cs[i]? == some close then i := i + 1
    else
      atStart := false
      if c.toNat ≥ 0x80 then return some (outsideComment c)
      if c == '"' || c == '\'' then
        -- A string or character literal ends at its closing quote or, unterminated, before the
        -- line end, which then still starts a line.
        i := i + 1
        while i < cs.size && cs[i]! != c && cs[i]! != '\n' do
          if cs[i]!.toNat ≥ 0x80 then return some (outsideComment cs[i]!)
          if cs[i]! == '\\' then
            if let some e := cs[i+1]? then
              if e.toNat ≥ 0x80 then return some (outsideComment e)
            i := i + 2
          else i := i + 1
        if cs[i]? == some c then i := i + 1
      else i := i + 1
  return none

/-- The files of a make-style dependency file (`-MD -MF`, with the target `-MT x`). -/
def depFiles (d : String) : Array String := Id.run do
  let d := (d.replace "\\\n" " ").replace "\\\r\n" " "
  let body := match d.splitOn "x:" with
    | _ :: rest => "x:".intercalate rest
    | [] => ""
  let mut out := #[]
  let mut cur := ""
  let cs := body.toList.toArray
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '\\' && (cs[i+1]? == some ' ' || cs[i+1]? == some '#') then
      cur := cur.push cs[i+1]!; i := i + 2
    else if c == '$' && cs[i+1]? == some '$' then
      cur := cur.push '$'; i := i + 2
    else if c.isWhitespace then
      unless cur.isEmpty do out := out.push cur
      cur := ""; i := i + 1
    else
      cur := cur.push c; i := i + 1
  unless cur.isEmpty do out := out.push cur
  return out

/-! ### The `lvcc` compiler (milestone 1b, *object-built*)

A unit whose bindings select `lvcc` (`(compiler := lvcc)`, or the option `verified_extern.compiler`)
is compiled by the pinned `lean-cc` instead of clang. Everything else of the facet stays: the
environment and caller-flag refusals, `--no-build`, the reader, the recorded bytes, the two clang
preprocessing passes and the scans of the snapshot, the raw unit and every header outside the
toolchain, and the symbol audit. Clang still checks the snapshot (`-fsyntax-only`, at the pinned
flags and the warning policy, after EmitC's declarations), but writes no object: it is a gate, not
the compiler.

**One text.** `lean-cc` compiles clang's preprocessed snapshot itself (`unit.i`, the text the scans
read and the gate checks), staged as a `.c` file: it contains no directive but clang's line
markers, so `lean-cc` reads no header and evaluates no conditional, and every predefined macro
(`__PIE__`, `__PIC__`, `__OPTIMIZE__`, `__clang__`, `__has_include`, …) has already been decided by
clang, the same way for the gate, the scans and the compile. What could still differ is a macro
that `lean-cc`'s preprocessor predefines and clang does not, which would expand in the snapshot's
text: so the snapshot may contain no identifier reserved to the implementation (`__x`, `_X`) other
than the keywords that are not macros (`lvccSnapshotProblem?`), nor `linux`, `unix` or `i386`. In
the pinned GNU dialect clang predefines `linux` and `unix` (to 1) and expands them before the
snapshot, so they reach it only after a unit's `#undef`, and then `lean-cc`'s preprocessor (the host
gcc's, at the same `-std=gnu17`) would expand them again (`RejectLvcc.UndefLinux`). And
a builtin survives preprocessing, so the two compilers could give one call two meanings (clang at
`-O2` folds `__builtin_constant_p` of a `static const` object to 1, lean-cc to 0): the snapshot may
call only the builtins of fixed arithmetic both compilers agree on (`lvccBuiltins`), and may
declare no reserved name, nor use one as a label (`reservedDecls`, on clang's AST): a unit's own
`__builtin_popcount` would
be its function for clang and the builtin for lean-cc. The gate, the
scans and lean-cc read one file, this run's own (`privDir`), which no other build writes. The
record's AST files and intake system files must all be files the snapshot's line
markers name (the unit, the facet's declarations and clang's headers): no header of the host's
reaches the unit.

**The pin.** `c/lean-cc-rev` names one commit of kim-em/lean-verified-c-compiler.
`scripts/lean-cc-pin.sh` builds `lean-cc` at that commit (with that commit's own toolchain, which is
not this repository's) and installs it as `c/.lake/lean-cc/<rev>/lean-cc` with `pin.json`
(`{rev, tree, sha256, toolchain, version}`). The installer and its installation are a trusted
provisioning boundary: nothing here can tell a binary built from that commit from another one that
the installation's `pin.json` describes. The facet takes no path and no variable for `lean-cc`
(`LEAN_CC` is refused as before): it runs that one file, after checking that `pin.json` names the
commit of `c/lean-cc-rev` and gives the file's SHA-256, so a binary changed after installation is
refused. Every AST record must name the same digest (`producer.executableSha256`, which `lean-cc`
takes from its own running file).

**The invocation** (`lvccArgs`, docs/LVCC-COMPILE.md upstream):
`lean-cc -c ./<name> -o <out>/verified_extern.o -fvcc-ast-record=<out>/verified_extern.o.vcc.json
-std=… -O… -ffp-contract=off -fno-pie`, in a cleared environment (`leanCcEnv`: `LC_ALL=C`,
`PATH=/usr/bin:/bin` for the host `gcc` that assembles, and a fresh `XDG_CACHE_HOME` of this run for
the frontend's own headers). `<name>` is the unit file's name (`<module>.c` for an inline unit),
given as `./<name>` so that a name beginning with `-` or `@` is not an option or a response file.
lean-cc runs in the directory of the staged snapshot, which is published at a path its bytes and
name give (`publishInput`, `objects/<module>/src/<key>/<name>`, with a key of fixed length, and a
name of more than 128 bytes replaced by its digest, `<digest>.c`, since lean-cc's driver writes
`0-<stem>.s` beside it; the logical name stays in `__FILE__`): lean-cc
derives the unit tag and the record's source from that path, so unchanged inputs give the same
object, record and identity, while the outputs, `<out>`, are this run's own. The preprocessing flags
(`-I`, `-D`, `-include`, the toolchain's headers) are clang's, already applied. Any diagnostic
`lean-cc` prints fails the unit (it has no `-Werror`).

**The checks** after the compile: `lean-cc --check-ast-record=<record> verified_extern.o` exits 0
and prints the post-intake unit's SHA-256; the record's producer digest is the pinned file's, its
object digest the object's, its unit digest the printed one, its profile `C.Profile.base`, its
source `./<name>` in the staged directory, and its files the snapshot's; the facet writes the
proof identity (`identity.json`, the record's `AstRecord.identity`) and its digest. `unit.json`
records the compiler, the pin, the staged snapshot, the record's digest, the unit's and the
identity's, and the flags that `lean-cc` cannot express (below). Until the frontend's elaborated
unit replaces the stand-in, nothing compares the identity with the unit a proof is about
(docs/LVCC-COMPILE.md, *The assumptions a consumer must meet*, item 2).

The symbol audit allows, for `lvcc` only, `lean-cc`'s one text anchor, `__vcc_text.Lv<tag>` for the
record's unit tag, a `LOCAL` `NOTYPE` symbol at offset 0 of `.text`; the object's `.note.vcc.unit`
is not a startup section.

**Dynamic exports.** `lean-cc` cannot give the verified symbols hidden visibility, so an `lvcc`
unit may not be linked with exported symbols. The authoritative check is the image check's, which
links the units itself and refuses `-rdynamic` with an `lvcc` unit. The guards in the Lake build are
best-effort: the facet `verified_extern.o` that libraries list is a check of each fetch of the unit
object (`unitObject`, not memoized; the object itself is the facet `verified_extern.unit`, built
once), which lets only Lake's own link of an executable without exported symbols take an `lvcc`
object (`lvccFetchProblem?`): it refuses a library's archives (`:static`, which cannot record how it
will be linked, and `:static.export`), its shared library (`:shared`), a module's (`:dynlib`, for
`precompileModules` and `--load-dynlib`), a root's link with exported symbols (`supportInterpreter`,
whose `-rdynamic` would put them in the dynamic symbol table), a root's link whose own
`moreLinkArgs` or `weakLinkArgs` export them or name a response or clang configuration file
(`exportingLinkArg?`), a root's link of shared libraries (`moreLinkLibs`, whose references the
linker resolves by exporting the definitions), and every other fetch (a custom target's). The
link diagnosis also refuses the `supportInterpreter` case (*The missing-facet diagnosis*). Not
covered: a link outside Lake of the unit's object, with arguments of its own. The fix is a
`lean-cc` that honours `-fvisibility=hidden`.

**The handoff.** The facet works in a private directory of this run (`objects/<module>/run-…`):
the reader's setup and the unit list, the unit's bytes, the snapshots, the gate, the compile and
the scans, so another build of the same module cannot replace a file between two steps. The
object, its record `unit.json` and for `lvcc` the AST record and identity are then published by
renaming their directory to one named by the digest of that record (with its paths relative to
the publication), `objects/<module>/<digest>`, whose path is what the facet returns to Lake: a
concurrent build cannot replace the object that was checked, and an edit that changes the record
but not the object (a comment) gives a directory of its own. A directory already published must
hold the same record, object, AST record and identity. The clang level does the same. The module's
directory `verified_extern/<module>/` keeps only reports for the scripts (`read.txt`, `setup.json`,
`unit.json`), which are not evidence. A failed run leaves its private directory behind. -/

/-- The fixture library whose modules take the `lean-cc` installed under
`c/.lake/lean-cc-fixture` (scratch copies of the pinned one, for the wrong-pin fixtures of
scripts/c-backend.sh) instead of `c/.lake/lean-cc`. That root is fixed: no path, option or variable
selects the `lean-cc` of any build, and every other module takes the pinned installation. -/
def lvccPinFixtureLib : Lean.Name := `CLvccPin

/-- The pinned `lean-cc`, as `scripts/lean-cc-pin.sh` installs it. -/
structure LeanCc where
  path : FilePath
  rev : String
  sha256 : String
  version : String

/-- The installation of the pinned `lean-cc` in the C backend's package directory `pkgDir`, checked
against `c/lean-cc-rev` and its own `pin.json` (*The pin*, above). -/
def pinnedLeanCc? (pkgDir : FilePath) (installRoot? : Option FilePath := none) :
    IO (Except String LeanCc) := do
  let revFile := pkgDir / "lean-cc-rev"
  let some rev ← (do return some (← IO.FS.readFile revFile).trimAscii.toString) <|> pure none
    | return .error s!"cannot read {revFile}"
  unless rev.length == 40 && rev.all (fun c => c.isDigit || ('a' ≤ c && c ≤ 'f')) do
    return .error s!"{revFile} does not hold a full commit hash"
  let d := installRoot?.getD (pkgDir / ".lake" / "lean-cc") / rev
  let exe := d / "lean-cc"
  let pin := d / "pin.json"
  let install := s!"provision it with `scripts/lean-cc-pin.sh` (in verified_extern's repository), \
    the trusted installer, which builds it from that commit"
  unless (← exe.pathExists) && (← pin.pathExists) do
    return .error s!"the pinned lean-cc (kim-em/lean-verified-c-compiler at {rev}, \
      `c/lean-cc-rev`) is not installed at {exe}; {install}"
  -- The file itself, not a link to another.
  unless (← IO.FS.realPath exe) == (← IO.FS.realPath d) / "lean-cc" do
    return .error s!"{exe} is a symbolic link; {install}"
  let j ← match Lean.Json.parse (← IO.FS.readFile pin) with
    | .ok j => pure j
    | .error e => return .error s!"{pin} is not JSON: {e}"
  let str (k : String) : String := (j.getObjValAs? String k).toOption.getD ""
  unless str "rev" == rev do
    return .error s!"the installation's {pin} names the commit `{str "rev"}`, not `{rev}` \
      (`c/lean-cc-rev`); {install}"
  let sha ← sha256File exe
  unless str "sha256" == sha do
    return .error s!"the lean-cc at {exe} has the SHA-256 {sha}, not the {str "sha256"} that the \
      installation's {pin} records: it changed after it was provisioned; {install}"
  return .ok { path := exe, rev, sha256 := sha, version := str "version" }

/-- The environment `lean-cc` runs in: none inherited. `PATH` finds the host `gcc` that assembles
(and the `sync` the record's publication runs); `XDG_CACHE_HOME`, a fresh directory of the facet's,
is where the frontend writes its own headers. -/
def leanCcEnv (cache : FilePath) : Array (String × Option String) :=
  #[("LC_ALL", some "C"), ("PATH", some "/usr/bin:/bin"), ("XDG_CACHE_HOME", some cache.toString)]

/-- The code-generation flags of the `clang` level that `lean-cc` (at the pin) cannot express, each
with why the unit is compiled without it rather than refused. Every flag that `lvccArgs` neither
keeps nor knows as a preprocessing flag is refused. -/
def lvccNotExpressed : Array (String × String) := #[
  ("-fstack-clash-protection", "lean-cc has no stack probing (its milestone 11): a frame larger \
    than the guard page is not probed"),
  ("-ffunction-sections", "placement only: lean-cc puts the unit's code in one `.text`"),
  ("-fdata-sections", "placement only: lean-cc puts the unit's data in one section per kind"),
  ("-fvisibility=hidden", "lean-cc gives the verified symbols default visibility; an `lvcc` unit \
    is refused in a link with exported symbols"),
  ("-fPIC", "lean-cc has no position-independent code yet (its milestone 6): an `lvcc` object \
    links into an executable only (a link that needs PIC fails in the linker), and is refused in \
    a link with exported symbols"),
  ("-Werror", "lean-cc has no `-Werror`; the facet fails the unit on any diagnostic lean-cc \
    prints, and the clang gate keeps `-Werror`")]

/-- The clang flags that only preprocess, and so act on the snapshot `lean-cc` compiles: those with
an argument, and those without. -/
def lvccPreprocessFlags : Array String × Array String :=
  (#["-I", "-isystem", "--sysroot", "-include", "-D", "-U"], #["-nostdinc", "-undef",
    "-Wno-unused-command-line-argument", "-Wall", "-Wmissing-prototypes", "-Wdate-time"])

/-- The `lean-cc` arguments for the clang flags `flags` (the facet's `flags`, as the `clang` level
derives them), and the code-generation flags compiled without (`lvccNotExpressed`), or the first
flag `lean-cc` cannot express. Kept: `-O…` (informational in `lean-cc`), `-std=…` and
`-ffp-contract=off` (lean-cc's profile has `fpContract` off). The preprocessing flags
(`lvccPreprocessFlags`, `-D`, `-U`, `-undef`, `-include`, `-fmacro-prefix-map=…`) are clang's,
applied to the snapshot. `-fno-pie` is added: no code-model macro is predefined (the snapshot has none left to
test, and may not name one). -/
def lvccArgs (flags : Array String) : Except String (Array String × Array (String × String)) := do
  let mut out := #[]
  let mut dropped := #[]
  let mut i := 0
  while i < flags.size do
    let f := flags[i]!
    if lvccPreprocessFlags.1.contains f then
      if flags[i+1]?.isNone then throw s!"`{f}` without an argument"
      i := i + 2
      continue
    if f.startsWith "-std=" || ["-O0", "-O1", "-O2", "-O3", "-Os", "-ffp-contract=off"].contains f
    then
      out := out.push f
    else if f.startsWith "-D" || f.startsWith "-U" || f.startsWith "-fmacro-prefix-map=" ||
        lvccPreprocessFlags.2.contains f then
      pure ()
    else if let some (_, why) := lvccNotExpressed.find? (·.1 == f) then
      unless dropped.any (·.1 == f) do dropped := dropped.push (f, why)
    else
      throw s!"the C flag `{f}` of the `clang` level has no `lean-cc` counterpart that \
        verified_extern knows"
    i := i + 1
  return (out.push "-fno-pie", dropped)

/-- The identifiers reserved to the implementation that an `lvcc` snapshot may contain: the
keywords and the GNU keyword spellings, none of which is a macro. -/
def lvccReservedAllowed : List String :=
  ["_Alignas", "_Alignof", "_Atomic", "_Bool", "_Complex", "_Generic", "_Imaginary", "_Noreturn",
    "_Static_assert", "_Thread_local", "__attribute__", "__attribute", "__extension__",
    "__inline", "__inline__", "__restrict", "__restrict__", "__const", "__const__", "__volatile",
    "__volatile__", "__signed", "__signed__", "__typeof", "__typeof__", "__alignof",
    "__alignof__", "__label__", "__real__", "__imag__", "__int128", "__auto_type", "__func__"]

/-- The builtins an `lvcc` snapshot may call: those of `lean-cc`'s slices at the pin
(`VerifiedCCSpec/Frontend/Slice.lean`, elaborated by lean-c-frontend's `Elab/Body.lean`) whose
meaning is fixed arithmetic that clang gives them too, whatever the optimisation level: the byte
swaps, the bit counts (both compilers leave `clz` and `ctz` of 0 undefined), the three generic
overflow-checking builtins, and `__builtin_unreachable` (undefined when reached, for both). Every
other builtin is refused, among them `__builtin_constant_p` and `__builtin_object_size` (whose
value depends on what the compiler folds: for clang at `-O2` and lean-cc they differ),
`__builtin_expect` (lean-cc does not evaluate its second operand; clang does),
`__builtin_trap` (each compiler terminates the program in its own way), `__builtin_memcpy`
(outside "fixed arithmetic"), the typed overflow builtins and the library builtins. -/
def lvccBuiltins : List String :=
  ["__builtin_bswap16", "__builtin_bswap32", "__builtin_bswap64", "__builtin_clz",
    "__builtin_clzl", "__builtin_clzll", "__builtin_ctz", "__builtin_ctzl", "__builtin_ctzll",
    "__builtin_popcount", "__builtin_popcountl", "__builtin_popcountll", "__builtin_add_overflow",
    "__builtin_sub_overflow", "__builtin_mul_overflow", "__builtin_unreachable"]

/-- The builtins a unit's preprocessed text may name, for clang and lean-c-frontend
(`verified_extern_c_units --same-tokens`, on clang's text, for every unit of either compiler):
`lvccBuiltins`, which lean-c-frontend elaborates as clang evaluates them (`Elab/Body.lean` at the
pin: the byte swaps, bit counts and overflow builtins as the operations of their C types, with
clang's result types; `__builtin_unreachable` undefined when reached); and those of `lean.h`'s
inline functions, which the frontend elaborates as clang defines them: `__builtin_memcpy` (a copy
of its constant or variable size), `__c11_atomic_fetch_sub`
(clang's, which the frontend follows, pointer scaling included), and `__builtin_expect`, whose
value is its first argument for both, and whose second argument the frontend drops: so the check
requires an integer literal there. No manifest has `elementwiseBuiltins`, so `lean.h` takes its
fallbacks for the `__builtin_elementwise_*` minimum and maximum (with the frontend's minimal
`isnan` and `signbit`), and those builtins are refused too. `__builtin_constant_p` and `__builtin_object_size` are refused
(clang at `-O2` and the frontend fold them differently), with every other builtin. -/
def clangBuiltins : List String :=
  lvccBuiltins ++ ["__builtin_expect", "__builtin_memcpy", "__c11_atomic_fetch_sub"]

/-- Whether `t` is an identifier reserved to the implementation (C17 7.1.3): `__x`, or `_X`. -/
def isReservedName (t : String) : Bool :=
  t.startsWith "__" || (t.startsWith "_" && (t.toList[1]?.getD ' ').isUpper)

/-- The reserved names (`isReservedName`) that the unit declares itself, in clang's AST of the
snapshot `j` (`-Xclang -ast-dump=json`): every declaration clang does not mark implicit (the
builtins a unit calls are implicit declarations), and every label (`LabelStmt`, which is not a
`*Decl` node). A builtin of `lvccBuiltins` that the unit declares or defines would be the unit's
own function for clang and the builtin for lean-cc; an allowlisted name may only be called. -/
partial def reservedDecls (j : Lean.Json) (acc : Array String := #[]) : Array String :=
  let acc := match j.getObjValAs? String "kind", j.getObjValAs? String "name" with
    | .ok k, .ok n =>
      let implicit := (j.getObjValAs? Bool "isImplicit").toOption.getD false
      if (k.endsWith "Decl" || k == "LabelStmt") && !implicit && isReservedName n &&
          !acc.contains n then acc.push n
      else acc
    | _, _ => acc
  match j.getObjValAs? (Array Lean.Json) "inner" with
  | .ok xs => xs.foldl (fun a x => reservedDecls x a) acc
  | .error _ => acc

/-- The names of builtins' name spaces (`builtinPrefixes` in `verified_extern_c_units`): a
`clang` unit may declare no name with one of these prefixes, nor use one as a label, since clang
would take the unit's declaration and lean-c-frontend the builtin (`clangDeclProblem?`). -/
def builtinPrefixes : List String :=
  ["__builtin", "__atomic_", "__c11_atomic_", "__sync_", "__scoped_atomic_", "__opencl_atomic_",
    "__hip_atomic_"]

/-- The names reserved to the implementation that the C unit in the snapshot `iFile` declares
(`reservedDecls`, on clang's AST: `-fsyntax-only -Xclang -ast-dump=json`, at the facet's
`flags`), for both compilers' checks. -/
def unitReservedDecls (mod : Lean.Name) (n : String) (cc : FilePath) (flags : Array String)
    (iFile privDir : FilePath) : JobM (Array String) := do
  let ast ← runOut cc.toString (#["-fsyntax-only", "-x", "cpp-output",
    iFile.toString] ++ flags ++ #["-Xclang", "-ast-dump=json"]) (cwd := some privDir)
  match Lean.Json.parse ast with
  | .ok j => pure (reservedDecls j)
  | .error e => error s!"verified_extern: clang's AST of the C unit `{n}` of `{mod}` is not \
      JSON: {e}"

/-- Why the snapshot `pp` (clang's preprocessed unit) is not one `lean-cc` compiles as clang does,
if it is not (*One text*): an identifier, in any line (the toolchain's headers included), that
`lean-cc` could predefine as a macro, a builtin outside `lvccBuiltins`, or a directive other than a
line marker. `linux` and `unix` are macros of clang's too at the pinned `-std=gnu17`, so they are
in the snapshot only if the unit undefined them, which `lean-cc`'s preprocessor would not see. -/
def lvccSnapshotProblem? (pp : String) : Option String := Id.run do
  for l in pp.splitOn "\n" do
    if l.startsWith "# " then continue
    if l.trimAscii.toString.startsWith "#" then return some s!"the directive `{l.trimAscii}`"
    for t in cTokens l do
      if t.startsWith "__builtin_" then
        unless lvccBuiltins.contains t do
          return some s!"the builtin `{t}`, which clang and lean-cc are not known to evaluate \
            alike (an `lvcc` unit may call {", ".intercalate (lvccBuiltins.map (s!"`{·}`"))} only)"
        continue
      if isReservedName t && !lvccReservedAllowed.contains t then
        return some s!"the identifier `{t}`, which `lean-cc`'s preprocessor may define as a macro \
          (clang does not)"
      if ["linux", "unix", "i386"].contains t then
        return some s!"the identifier `{t}`, which `lean-cc`'s preprocessor may define as a macro"
  return none

/-- `lean-cc`'s label for the start of the unit's `.text` (`VerifiedCC.Backend.X64.startLabel`):
`__vcc_text.Lv` and the unit tag, each character other than a letter or digit written as `_`, its
code point in hexadecimal, and `_` (`encTag`). -/
def lvccTextAnchor (tag : String) : String :=
  "__vcc_text.Lv" ++ String.join (tag.toList.map fun c =>
    if c.isAlphanum then c.toString else "_" ++ String.ofList (Nat.toDigits 16 c.toNat) ++ "_")

/-- `C.Profile.base`, the one profile `lean-cc` compiles under, member by member in the canonical
order of `AstRecord.identity`. -/
def lvccBaseProfile : Array (String × String) := #[("aliasing", "unchecked"),
  ("restrict", "ignored"), ("fpContract", "off"), ("loops", "preserved"), ("overflow", "undefined")]

/-- The proof identity of a checked AST record (`Driver.AstRecord.identity`): the compact rendering
of `{unit: <unit.document>, opts: {unitTag: <config.unitTag.tag>, profile: <config.profile>}}`, the
profile in its canonical order; or why the record has none. -/
def lvccIdentity (r : Lean.Json) : Except String String := do
  let doc ← (← r.getObjVal? "unit").getObjValAs? String "document"
  let config ← r.getObjVal? "config"
  let tag ← (← config.getObjVal? "unitTag").getObjValAs? String "tag"
  let profile ← config.getObjVal? "profile"
  let .obj members := profile | throw "`config.profile` is not an object"
  unless members.size == lvccBaseProfile.size do throw "`config.profile` is not `C.Profile.base`"
  for (k, v) in lvccBaseProfile do
    unless (profile.getObjValAs? String k).toOption == some v do
      throw s!"`config.profile.{k}` is not `{v}` (`C.Profile.base`)"
  let profileText := "{" ++ ",".intercalate (lvccBaseProfile.toList.map fun (k, v) =>
    (Lean.Json.str k).compress ++ ":" ++ (Lean.Json.str v).compress) ++ "}"
  return "{\"unit\":" ++ (Lean.Json.str doc).compress ++ ",\"opts\":{\"unitTag\":" ++
    (Lean.Json.str tag).compress ++ ",\"profile\":" ++ profileText ++ "}}"

/-- The first line of `cmd --version` in `lean-cc`'s environment: the host tools it runs. -/
def hostVersion (cmd : String) (cache : FilePath) : IO String := do
  let out ← IO.Process.output {
    cmd, args := #["--version"], env := leanCcEnv cache, inheritEnv := false }
  unless out.exitCode == 0 do throw <| IO.userError s!"verified_extern: `{cmd} --version` failed"
  return (out.stdout.splitOn "\n").head!

/-- The file `name` holding `bytes`, at a path that only these bytes and this name give:
`root/<key>/<name>`, where `<key>` (32 hexadecimal digits, whatever the name's length) is the
SHA-256 of the name and of the bytes' SHA-256. It is written in `tmp` (a fresh directory of this
run) and published by renaming that directory, so it is never written in place; a directory already
published must hold the same bytes. -/
def publishInput (root tmp : FilePath) (name : String) (bytes : ByteArray) : JobM FilePath := do
  IO.FS.createDirAll tmp
  IO.FS.writeBinFile (tmp / name) bytes
  let keyFile := tmp.withExtension "key"
  IO.FS.writeFile keyFile s!"{name}\n{← sha256File (tmp / name)}\n"
  let d := root / ((← sha256File keyFile).take 32).toString
  IO.FS.createDirAll root
  unless ← d.pathExists do
    discard <| (do IO.FS.rename tmp d; pure true) <|> pure false
  let f := d / name
  unless (← f.pathExists) && (← IO.FS.readBinFile f) == bytes do
    error s!"verified_extern: {f} does not hold the bytes its name gives; remove {d} and build \
      again"
  return f

/-- Writes the facet's report `name` (`read.txt`, `setup.json`, `unit.json`: for the scripts, not
evidence) into the module's directory `dir`, by renaming a file of this run's `privDir`. -/
def publishReport (privDir dir : FilePath) (name text : String) : IO Unit := do
  IO.FS.writeFile (privDir / s!"{name}.report") text
  IO.FS.rename (privDir / s!"{name}.report") (dir / name)

/-- Removes the file `f`, if it is there. -/
def removeIfThere (f : FilePath) : IO Unit :=
  try IO.FS.removeFile f catch _ => pure ()

/-- What `lvccCompile` gives the facet: the `lvcc` part of `unit.json`, what the trace mixes in,
the snapshot lean-cc compiled, the text anchor the object may have, and the record's digest. -/
structure LvccOut where
  json : Array (String × Lean.Json)
  trace : Hash
  snap : ByteArray
  anchor : String
  recSha : String
  idSha : String

/-- The `lvcc` compile of the C unit `n` of the module `mod` (*The `lvcc` compiler*): the clang
gate on this run's snapshot `iFile` at the facet's `flags`, the snapshot check, `lean-cc` on that
snapshot staged under `objRoot` at a path its bytes and `logical` (its file name, or a bounded one
it gives) give, writing
`oFile` and its record into `outDir`, and the record's check. `privDir` is this run's directory. -/
def lvccCompile (mod : Lean.Name) (n : String) (leanCc : LeanCc) (cc : FilePath)
    (flags : Array String) (objRoot privDir outDir oFile iFile : FilePath) (logical : String) :
    JobM LvccOut := do
  -- The clang gate: the same snapshot, at the same flags, with no object; its AST, for the names
  -- the unit declares (`reservedDecls`): a builtin's name may only be called.
  let decls ← unitReservedDecls mod n cc flags iFile privDir
  let (lccFlags, notExpressed) ← match lvccArgs flags with
    | .ok r => pure r
    | .error e => error s!"verified_extern: the C unit `{n}` of `{mod}` cannot be compiled \
        by lean-cc at the pinned flags: {e}"
  -- One text (*The `lvcc` compiler*): lean-cc compiles the snapshot the gate checked and the
  -- scans read, this run's own, read once here.
  let snapshot ← IO.FS.readBinFile iFile
  let some snapText := String.fromUTF8? snapshot
    | error s!"verified_extern: the snapshot of `{mod}` is not UTF-8"
  if let some why := lvccSnapshotProblem? snapText then
    error s!"verified_extern: the C unit `{n}` of `{mod}` uses, after clang's \
      preprocessing, {why}; lean-cc compiles clang's snapshot, which must mean the same to both"
  if let some d := decls[0]? then
    error s!"verified_extern: the C unit `{n}` of `{mod}` declares `{d}` (a declaration or a \
      label), a name reserved to the implementation; an `lvcc` unit may name a builtin only to \
      call it, since clang would take the unit's declaration and lean-cc the builtin"
  -- The staged file's path is the unit's identity for lean-cc (its unit tag, the record's
  -- source): one its bytes and name give, so unchanged inputs compile to the same object and
  -- record.
  -- lean-cc's driver writes `0-<stem>.s` beside the file it compiles, so a long name would
  -- overflow a path component (255 bytes): a name of more than 128 bytes is staged under the
  -- digest of the name instead (the logical name stays in the snapshot, in `__FILE__`).
  let driverName ← if logical.utf8ByteSize ≤ 128 then pure logical else do
    IO.FS.writeFile (privDir / "logical.name") logical
    pure s!"{((← sha256File (privDir / "logical.name")).take 32).toString}.c"
  let staged ← publishInput (objRoot / "src") (privDir / "stage") driverName snapshot
  let some stage := staged.parent | error s!"verified_extern: {staged} has no directory"
  let cache := privDir / "xdg"
  IO.FS.createDirAll cache
  let recFile := outDir / "verified_extern.o.vcc.json"
  let lccEnv := leanCcEnv cache
  -- `./`: a file name beginning with `-` or `@` is not an option or a response file.
  let path := s!"./{driverName}"
  let compileArgs := #["-c", path, "-o", oFile.toString, s!"-fvcc-ast-record={recFile}"] ++
    lccFlags
  let out ← IO.Process.output {
    cmd := leanCc.path.toString, args := compileArgs, cwd := some stage, env := lccEnv,
    inheritEnv := false }
  unless out.exitCode == 0 && out.stderr.isEmpty do
    error s!"verified_extern: lean-cc did not compile the C unit `{n}` of `{mod}` \
      {if out.exitCode == 0 then "without a diagnostic" else "(the `lvcc` compiler takes units \
      inside lean-cc's current language slices only)"}:\n{out.stdout}{out.stderr}"
  unless (← IO.FS.readBinFile staged) == snapshot do
    error s!"verified_extern: the staged snapshot {staged} of `{mod}` changed while lean-cc read it"
  -- The record check (docs/LVCC-COMPILE.md, *Checking a record*).
  let chk ← IO.Process.output {
    cmd := leanCc.path.toString, args := #[s!"--check-ast-record={recFile}", oFile.toString],
    cwd := some privDir, env := lccEnv, inheritEnv := false }
  unless chk.exitCode == 0 do
    error s!"verified_extern: lean-cc's check of the AST record of `{mod}` failed:\n\
      {chk.stdout}{chk.stderr}"
  let unitSha := ((chk.stdout.splitOn "(unit SHA-256 ")[1]?.map (·.take 64 |>.toString)).getD ""
  let r ← match Lean.Json.parse (← IO.FS.readFile recFile) with
    | .ok r => pure r
    | .error e => error s!"verified_extern: the AST record {recFile} is not JSON: {e}"
  let get (path : List String) : Option Lean.Json := path.foldlM (fun j k =>
    (j.getObjVal? k).toOption) r
  let getS (path : List String) : String := match get path with
    | some (.str s) => s
    | _ => ""
  let objSha ← sha256File oFile
  let realStage ← IO.FS.realPath stage
  let problems : List (Bool × String) := [
    (getS ["producer", "executableSha256"] == leanCc.sha256,
      s!"names the lean-cc `{getS ["producer", "executableSha256"]}`, not the pinned \
        {leanCc.sha256}"),
    (getS ["object", "sha256"] == objSha, s!"names the object {getS ["object", "sha256"]}, \
      not {oFile} ({objSha})"),
    (unitSha.length == 64 && getS ["unit", "sha256"] == unitSha,
      s!"has the unit digest {getS ["unit", "sha256"]}, but the check printed `{chk.stdout}`"),
    (getS ["source", "path"] == path && getS ["source", "cwd"] == realStage.toString,
      s!"names the source {getS ["source", "path"]} in {getS ["source", "cwd"]}, not the \
        staged {path} in {realStage}"),
    (getS ["source", "cpath"] == "" && getS ["source", "cIncludePath"] == "",
      "records an include-path variable")]
  if let some (_, why) := problems.find? (!·.1) then
    error s!"verified_extern: the AST record {recFile} of `{mod}` {why}"
  -- Every file the record's AST and intake name is one the snapshot's line markers name: no
  -- header reached lean-cc but through clang's snapshot.
  let markers := markerFiles snapText
  let astFiles : Array String := match get ["ast", "document"] with
    | some (.str d) => match Lean.Json.parse d with
      | .ok a => ((a.getObjValAs? (Array String) "files").toOption).getD #["<unreadable>"]
      | .error _ => #["<unreadable>"]
    | _ => #["<unreadable>"]
  let sysFiles := ((get ["intakeInputs", "systemFiles"]).bind
    (fun j => (Lean.fromJson? j : Except String (Array String)).toOption)).getD #["<unreadable>"]
  if let some f := (astFiles ++ sysFiles).find? (!markers.contains ·) then
    error s!"verified_extern: the AST record {recFile} of `{mod}` names the file `{f}`, \
      which is not one of clang's snapshot: lean-cc read a header clang did not"
  let tag := getS ["config", "unitTag", "tag"]
  let identity ← match lvccIdentity r with
    | .ok s => pure s
    | .error e => error s!"verified_extern: the AST record {recFile} of `{mod}` has no \
        proof identity: {e}"
  let idFile := outDir / "identity.json"
  IO.FS.writeFile idFile identity
  let recSha ← sha256File recFile
  let idSha ← sha256File idFile
  let gcc ← hostVersion "/usr/bin/gcc" cache
  let as ← hostVersion "/usr/bin/as" cache
  let json := #[("leanCc", Lean.Json.mkObj [("rev", leanCc.rev), ("path", leanCc.path.toString),
      ("sha256", leanCc.sha256), ("version", leanCc.version)]),
    ("source", staged.toString),
    ("record", recFile.toString), ("recordSha256", recSha), ("unitSha256", unitSha),
    ("identity", idFile.toString), ("identitySha256", idSha),
    ("arguments", Lean.toJson compileArgs), ("host", Lean.toJson #[gcc, as]),
    ("notExpressed", Lean.Json.arr <| notExpressed.map fun (f, why) =>
      Lean.Json.mkObj [("flag", f), ("why", why)])]
  let trace := (Hash.ofString leanCc.sha256).mix (Hash.ofString recSha) |>.mix
    (Hash.ofString gcc) |>.mix (Hash.ofString as)
  return { json, trace, snap := snapshot, anchor := lvccTextAnchor tag, recSha, idSha }

/-! ### The pinned environment's flags -/

/-- Why the files of the git checkout `dir` are not those of the commit `rev`, if they are not
(`what` names the checkout). Git's index is not trusted (an `assume-unchanged` file is reported
clean whatever its bytes): no tracked file may be flagged `assume-unchanged` or `skip-worktree`
(`git ls-files -v`: every tag `H`); every file of `rev`'s tree (`git ls-tree -r`) is a regular
file of the checkout (not a symbolic link, and no submodule), whose bytes, read from the disk
(`git hash-object --no-filters`, which reads the files themselves and applies no filter), have
the tree's blob hash; and git sees no file it does not ignore that the tree does not have (`git
status --porcelain`: an untracked source Lake could build, or a header beside the frontend's). -/
def checkoutProblem? (pkgDir : FilePath) (rev what : String) : IO (Option String) := do
  -- The repository's root: a package may be a subdirectory of it (Lake's `subDir`), and the
  -- tree's paths are the root's.
  let topArgs := #["rev-parse", "--show-toplevel"]
  let top ← IO.Process.output { cmd := "git", args := topArgs, cwd := pkgDir }
  unless top.exitCode == 0 do
    return some s!"{what} ({pkgDir}) is not a git checkout"
  let dir : FilePath := top.stdout.trimAscii.toString
  let git (args : Array String) : IO (Option String) := do
    let o ← IO.Process.output { cmd := "git", args, cwd := dir }
    return if o.exitCode == 0 then some o.stdout else none
  let some flags ← git #["ls-files", "-v", "-z"]
    | return some s!"`git ls-files` fails in {what} ({dir})"
  for e in flags.splitOn "\x00" do
    if e.isEmpty then continue
    unless e.startsWith "H " do
      let tag := (e.take 1).toString
      let why := if tag == "S" then "skip-worktree" else if tag.toLower == tag then
        "assume-unchanged" else s!"`{tag}`"
      return some s!"the file `{(e.drop 2).toString}` of {what} ({dir}) is marked {why} in git's \
        index, so git does not compare it with the commit"
  let some tree ← git #["ls-tree", "-r", "-z", "--full-tree", rev]
    | return some s!"`git ls-tree {rev}` fails in {what} ({dir})"
  let mut files : Array (String × String) := #[]
  for e in tree.splitOn "\x00" do
    if e.isEmpty then continue
    let [info, path] := e.splitOn "\t" | return some s!"`git ls-tree` gives `{e}` in {what}"
    let [mode, kind, hash] := info.splitOn " " | return some s!"`git ls-tree` gives `{e}` in {what}"
    unless kind == "blob" && (mode == "100644" || mode == "100755") do
      return some s!"the commit `{rev}` of {what} has `{path}` as a `{kind}` of mode {mode}; the C \
        backend checks regular files only"
    if path.contains '\n' then return some s!"the commit `{rev}` of {what} has a file name with a \
      line end"
    let md? ← try some <$> (dir / path).symlinkMetadata catch _ => pure none
    unless md?.any (·.type == .file) do
      return some s!"the file `{path}` of {what} ({dir}) is not a regular file of the checkout"
    files := files.push (path, hash)
  let mut k := 0
  while k < files.size do
    let chunk := files.extract k (k + 256)
    let some out ← git (#["hash-object", "--no-filters", "--"] ++ chunk.map (·.1))
      | return some s!"`git hash-object` fails in {what} ({dir})"
    let hashes := (out.splitOn "\n").filter (!·.isEmpty)
    unless hashes.length == chunk.size do
      return some s!"`git hash-object` gives {hashes.length} hashes for {chunk.size} files in {what}"
    for ((path, want), got) in chunk.toList.zip hashes do
      unless got == want do
        return some s!"the file `{path}` of {what} ({dir}) is not the commit `{rev}`'s (its bytes \
          hash to {got}, not {want})"
    k := k + 256
  let some st ← git #["status", "--porcelain"]
    | return some s!"`git status` fails in {what} ({dir})"
  unless st.isEmpty do
    return some s!"{what} ({dir}) has files that are not the commit `{rev}`'s \
      ({st.trimAscii.toString})"
  return none

/-- Why the workspace `ws`'s lean-c-frontend is not the pinned one, if it is not: the package
`LeanCFrontend`'s checkout must be at `frontendRev` (`git rev-parse HEAD` in its directory), and its
files must be that commit's, read from the disk (`checkoutProblem?`), and so must those of every
package lean-c-frontend requires (its `lake-manifest.json`), at the commit the workspace's manifest
gives: the units check (`verified_extern_c_units`) and `lean-cfront-embed` are built from these
packages, so they are that code. -/
def frontendProblem? (ws : Workspace) : IO (Option String) := do
  let some p := ws.findPackageByName? `LeanCFrontend
    | return some "the package `LeanCFrontend` (lean-c-frontend) is not in the workspace"
  let out ← IO.Process.output { cmd := "git", args := #["rev-parse", "HEAD"], cwd := p.dir }
  let rev := out.stdout.trimAscii.toString
  unless out.exitCode == 0 && rev == frontendRev do
    return some s!"the workspace's `LeanCFrontend` ({p.dir}) is at the commit \
      `{if out.exitCode == 0 then rev else "unknown: " ++ out.stderr.trimAscii.toString}`, not \
      `{frontendRev}`, which verified_extern's C backend requires; require lean-c-frontend at \
      that commit (or drop your own requirement of it)"
  if let some why ← checkoutProblem? p.dir frontendRev "the workspace's `LeanCFrontend`" then
    return some s!"{why}; verified_extern's C backend runs lean-c-frontend's code at \
      `{frontendRev}` only"
  -- The packages lean-c-frontend requires, at the commits the workspace's manifest gives.
  let entries (f : FilePath) : IO (Array Lean.Json) := do
    let j ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile f))
    IO.ofExcept (j.getObjValAs? (Array Lean.Json) "packages")
  let feDeps ← entries (p.dir / "lake-manifest.json")
  let wsEntries ← entries (ws.root.dir / "lake-manifest.json")
  for d in feDeps do
    let some name := (d.getObjValAs? String "name").toOption
      | return some "lean-c-frontend's `lake-manifest.json` has a package with no name"
    let some e := wsEntries.find? (fun e => (e.getObjValAs? String "name").toOption == some name)
      | return some s!"the workspace's `lake-manifest.json` has no package `{name}`, which \
          lean-c-frontend requires"
    let some dep := ws.findPackageByName? name.toName
      | return some s!"the package `{name}`, which lean-c-frontend requires, is not in the \
          workspace"
    let some depRev := (e.getObjValAs? String "rev").toOption
      | return some s!"the workspace's manifest gives no commit for `{name}`"
    if let some why ← checkoutProblem? dep.dir depRev s!"the workspace's `{name}`" then
      return some s!"{why}; verified_extern's C backend runs lean-c-frontend's code (and its \
        dependencies') at the pinned commits only"
  return none

/-- The check of the workspace's lean-c-frontend (`frontendProblem?`), once per build: the
facets and `cRecords` all fetch this one job (`frontendEmbedJob`), which Lake runs once in a
build and never saves, so every build checks the checkouts again. -/
target frontend_checkout : Unit := do
  let ws ← getWorkspace
  Job.async do
    if let some why ← frontendProblem? ws then error s!"verified_extern: {why}"

/-- The pinned `lean-cfront-embed`: the executable of the package `LeanCFrontend` that this
package requires, which Lake builds from it at the required commit. The facet runs this build and
no other copy (no path, option or variable selects another). -/
def frontendEmbedExe : FetchM LeanExe := do
  let some p := (← getWorkspace).findPackageByName? `LeanCFrontend
    | error "verified_extern: the package `LeanCFrontend` (lean-c-frontend) is not in the workspace"
  let some e := p.findLeanExe? `«lean-cfront-embed»
    | error "verified_extern: the package `LeanCFrontend` has no executable `lean-cfront-embed`"
  return e

/-- The pinned `lean-cfront-embed`'s path, once the build's check of lean-c-frontend
(`frontend_checkout`) has passed. -/
def frontendEmbedJob : FetchM (Job FilePath) := do
  let pkg ← cPackage
  let exe ← (← frontendEmbedExe).exe.fetch
  if h : pkg.keyName = __name__ then
    let np : NPackage __name__ := ⟨pkg, h⟩
    let chk ← fetch (np.toPackage.target `frontend_checkout)
    return exe.zipWith (fun path _ => path) chk
  else error s!"verified_extern: the C backend's package is `{pkg.keyName}`, not `{__name__}`"

/-- The toolchain's C flags (`lean.ccFlags`) without its search directories (`-I`, `-isystem`):
the unit's search list is its manifest's alone (`manifestFlags`). `-nostdinc` is kept, and added if
it is missing. -/
def toolchainFlags (cc : Array String) : Array String := Id.run do
  let mut out := #[]
  let mut i := 0
  while i < cc.size do
    let f := cc[i]!
    if f == "-I" || f == "-isystem" then i := i + 2; continue
    if f.startsWith "-I" || (f.startsWith "-isystem" && f != "-isystem") then i := i + 1; continue
    out := out.push f
    i := i + 1
  return if out.contains "-nostdinc" then out else out.push "-nostdinc"

/-- The two preprocessing passes of the facet (step 5), each alone, with the clang `cc` at
`flags`: the unit `cFile` from clang's standard input, run in `lookupDir` (`/bin/sh` only
redirects the staged bytes, in the cleared environment); and the declarations `declsFile` at
`declFlags`, the toolchain's own macros and no header, whatever the unit's manifest gives. Writes
`unit<tag>.i`/`.d` and `decls<tag>.i`/`.d` in `privDir`, and returns the declarations' output, the
unit's, and their dependency files. -/
def preprocessApart (cc : FilePath) (flags declFlags : Array String)
    (cFile declsFile lookupDir privDir : FilePath)
    (tag : String) : JobM (ByteArray × ByteArray × String × String) := do
  let (ui, ud) := (privDir / s!"unit{tag}.i", privDir / s!"unit{tag}.d")
  let (di, dd) := (privDir / s!"decls{tag}.i", privDir / s!"decls{tag}.d")
  discard <| runOut "/bin/sh" (#["-c", "f=$1; shift; exec \"$@\" < \"$f\"", "sh",
    cFile.toString, cc.toString, "-E", "-x", "c", "-", "-o", ui.toString, "-MD", "-MF",
    ud.toString, "-MT", "x"] ++ flags) (cwd := some lookupDir)
  discard <| runOut cc.toString (#["-E", "-x", "c", declsFile.toString, "-o", di.toString,
    "-MD", "-MF", dd.toString, "-MT", "x"] ++ declFlags) (cwd := some privDir)
  return (← IO.FS.readBinFile di, ← IO.FS.readBinFile ui, ← IO.FS.readFile dd,
    ← IO.FS.readFile ud)

/-- The macros clang predefines that its `-dM` does not list (`__FLT_EVAL_METHOD__`): the facet
expands them with the unit's flags, for `verified_extern_c_units --same-macros`, which requires
this list to be its own `unlistedMacros`. -/
def unlistedMacros : Array String := #["__FLT_EVAL_METHOD__"]

/-- lean-c-frontend's features header (`Headers.featuresName` there), which its own command line
for a host clang includes first. -/
def featuresHeader : String := "__lean_cfront_features.h"

/-- The clang flags of a unit's pinned environment, from the manifest as `verified_extern_c_units`
lists it (`roots`, in manifest order, each with its real directory, and `macroArgs`), the
directory `feDir` where the facet wrote the frontend's headers, and the unit's logical name
`logical` (docs/INTERFACE.md upstream, *The frontend root on the disk*):
- the search list in manifest order: `-I` for a user root, `-isystem` for a system root and for
  `frontend` (`feDir`). Clang searches every `-I` before every `-isystem`, so a manifest whose
  search list has a user root after a system root is refused;
- the frontend's macros, as lean-c-frontend's own command line for a host clang sets them
  (`macroArgs`, from `ExternalCpp.cppArgs` there: `-undef`, so none of clang's own predefined
  macros, such as `__OPTIMIZE__` or `__PIC__`; `-D` and `-U` for the frontend's predefined macros;
  then the manifest's `-D` and `-U`, in order), and its features header (`-include`, from `feDir`:
  `__has_builtin`, `__has_feature` and `__has_extension` answer as the frontend does);
- `__FILE__` and `__BASE_FILE__` as the frontend gives them, the logical names: the unit, read
  from standard input, is `logical`; a file found next to it (`./h.h`) is in its logical directory;
  and a file of a root's directory is under the root's name.

The dialect (`-std=gnu17`) is `pinnedFlags`', which `verified_extern_c_units` requires the
manifest to give. -/
def manifestFlags (roots : Array Lean.Json) (macroArgs : Option (Array String)) (feDir : FilePath)
    (logical : String) :
    Except String (Array String) := do
  let mut out := #[]
  let mut maps := #[s!"-fmacro-prefix-map=<stdin>={logical}"]
  let dir := match logical.splitOn "/" with
    | [] | [_] => ""
    | ps => "/".intercalate ps.dropLast ++ "/"
  maps := maps.push s!"-fmacro-prefix-map=./={dir}"
  let mut systemSeen := none
  for r in roots do
    let name ← r.getObjValAs? String "name"
    let system ← r.getObjValAs? Bool "system"
    let search ← r.getObjValAs? Bool "search"
    let frontend ← r.getObjValAs? Bool "frontend"
    let d : String ← if frontend then pure feDir.toString else r.getObjValAs? String "dir"
    -- With the separator on both sides, so that the map of `outer` does not match the directory
    -- `outer_extra` (clang compares the raw prefix).
    let dSep := if d.endsWith "/" then d else d ++ "/"
    maps := maps.push s!"-fmacro-prefix-map={dSep}={name}/"
    unless search do continue
    if system || frontend then
      out := out ++ #["-isystem", d]
      systemSeen := systemSeen <|> some name
    else
      if let some s := systemSeen then
        throw s!"its manifest's search list has the user root `{name}` after the system root \
          `{s}`; clang searches every `-I` before every `-isystem`, so it would search them in \
          another order than the frontend: put the user roots first"
      out := out ++ #["-I", d]
  -- A module with no unit (`none`) has clang's own macros, for EmitC's declarations alone.
  let some macroArgs := macroArgs | return out ++ maps
  unless macroArgs.contains "-undef" do
    throw "its macros are not lean-c-frontend's (no `-undef`)"
  return out ++ macroArgs ++ #["-include", (feDir / featuresHeader).toString] ++ maps

/-- Why the files clang read for the unit alone, `got` (each real path with its SHA-256), are not
exactly the files its record pins, `reads` (as `verified_extern_c_units` lists them: each logical
path, its SHA-256 and where it is, a real path or a frontend header written under `feDir`), if they
are not. The unit itself is read from standard input (`-`, not listed), and `reads` has no
primary file's first read, whose SHA-256 `verified_extern_c_units` checked against the unit's
bytes (for `include_c`); an inline unit's read of a file at its own logical name is a read like
any other. The frontend's features header, which the frontend reads for every unit and the record
leaves out, is not listed either (`checkReads`). -/
def readsProblem? (reads : Array Lean.Json) (feDir : String) (got : Array (String × String)) :
    Option String := Id.run do
  let mut want : Array (String × String × String) := #[]
  for r in reads do
    let p := (r.getObjValAs? String "path").toOption.getD "?"
    let h := (r.getObjValAs? String "sha256").toOption.getD "?"
    let at_ := (r.getObjVal? "at").toOption
    let disk := match at_.bind (·.getObjValAs? String "disk" |>.toOption),
        at_.bind (·.getObjValAs? String "frontend" |>.toOption) with
      | some d, _ => d
      | none, some f => feDir ++ "/" ++ f
      | none, none => "?"
    want := want.push (p, disk, h)
  for (f, h) in got do
    match want.find? (·.2.1 == f) with
    | none => return some s!"clang read the file {f}, which its record does not pin (the frontend \
        did not read it), so clang would compile other text than the frontend elaborated"
    | some (p, _, h') =>
      unless h == h' do
        return some s!"clang read `{p}` ({f}) with the SHA-256 {h}, but its record pins {h'}"
  for (p, d, _) in want do
    unless got.any (·.1 == d) do
      return some s!"its record pins `{p}` ({d}), which clang did not read, so clang would \
        compile other text than the frontend elaborated"
  return none

/-- The frontend's own headers, written by the pinned `lean-cfront-embed headers` (`embed`) into
`tmp`, a directory of this run (step 4 of the facet): each file's SHA-256 is the one it printed,
and every read of `frontend/…` in the unit's record (`reads`, of the unit `n` of `mod`) has that
digest; the header set is the minimal `<math.h>`'s for a manifest with `minimalMath` (`minimal`,
`headers --minimal-math`). The directory is then published under `root` at a path the printed digests give (as
`publishInput` does a file), since its path is in the snapshot's line markers; the published
files are checked against the digests again. Returns the published directory. -/
def writeFrontendHeaders (embed tmp root : FilePath) (reads : Array Lean.Json) (n : String)
    (mod : Lean.Name) (minimal : Bool) : JobM FilePath := do
  let feDir := tmp
  let feOut ← runOut embed.toString
    ((if minimal then #["headers", "--minimal-math"] else #["headers"]) ++ #["--out", feDir.toString])
  let feSums := (feOut.splitOn "\n").filter (· ≠ "") |>.map fun l =>
    match l.splitOn "  " with
    | [h, f] => (f, h)
    | _ => ("", l)
  let feShas ← sha256Files (feSums.map (feDir / ·.1 |>.toString)).toArray
  for ((f, h), got) in feSums.zip feShas.toList do
    unless f != "" && h == got do
      error s!"verified_extern: the frontend header `{f}` that `lean-cfront-embed headers` wrote \
        has the SHA-256 {got}, not the {h} it printed"
  for r in reads do
    let some fe := (r.getObjVal? "at").toOption.bind (·.getObjValAs? String "frontend" |>.toOption)
      | continue
    let want := (r.getObjValAs? String "sha256").toOption.getD ""
    match feSums.find? (·.1 == fe) with
    | some (_, h) =>
      unless h == want do
        error s!"verified_extern: the C unit `{n}` of `{mod}` read the frontend header \
          `frontend/{fe}` with the SHA-256 {want}, but the pinned `lean-cfront-embed headers` \
          writes it with {h}: the header digests do not match, so clang would not compile the \
          bytes the frontend elaborated"
    | none =>
      error s!"verified_extern: the C unit `{n}` of `{mod}` read the frontend header \
        `frontend/{fe}`, which the pinned `lean-cfront-embed headers` does not write"
  let keyFile := tmp.withExtension "key"
  IO.FS.writeFile keyFile feOut
  let d := root / ((← sha256File keyFile).take 32).toString
  IO.FS.createDirAll root
  unless ← d.pathExists do
    discard <| (do IO.FS.rename tmp d; pure true) <|> pure false
  let pubShas ← sha256Files (feSums.map (d / ·.1 |>.toString)).toArray
  unless pubShas.toList == feSums.map (·.2) do
    error s!"verified_extern: the frontend headers under {d} do not hold the bytes their name \
      gives; remove {d} and build again"
  return d

/-- The files the unit alone reads, as clang's dependency file `deps` (relative to `lookupDir`)
lists them, are exactly those its record pins (`readsProblem?`). -/
def checkReads (deps : FilePath) (lookupDir : FilePath) (reads : Array Lean.Json) (feDir : FilePath)
    (n : String) (mod : Lean.Name) : JobM Unit := do
  let files := (depFiles (← IO.FS.readFile deps)).filter (· != "-")
  let features ← IO.FS.realPath (feDir / featuresHeader)
  let mut got : Array (String × String) := #[]
  for d in files do
    let real ← IO.FS.realPath (lookupDir / d)
    if real == features then continue
    got := got.push (real.toString, ← sha256File real)
  if let some why := readsProblem? reads feDir.toString got then
    error s!"verified_extern: the C unit `{n}` of `{mod}`: {why}"

/-- Clang's predefined macros, with exactly the unit's flags (`flags`), on an empty unit from its
standard input in `lookupDir` (`-dM -E`), and its expansions of the macros `-dM` does not list
(`unlistedMacros`), are lean-c-frontend's set for the unit's manifest, `preFile`
(`verified_extern_c_units --same-macros`, `lister`: `Pinned.Manifest.predefines`,
lean-c-frontend#279, whose digest the record keeps), with the definitions of the frontend's
features header beside it. -/
def checkMacros (cc : FilePath) (flags : Array String) (lister lookupDir privDir : FilePath)
    (preFile n : String) (mod : Lean.Name) : JobM Unit := do
  let macrosFile := privDir / "unit-macros.h"
  discard <| runOut "/bin/sh" (#["-c", "exec \"$@\" < /dev/null", "sh", cc.toString,
    "-dM", "-E", "-x", "c", "-", "-o", macrosFile.toString] ++ flags) (cwd := some lookupDir)
  let probeIn := privDir / "unit-probe.c"
  let probeOut := privDir / "unit-probe.i"
  IO.FS.writeFile probeIn (String.join (unlistedMacros.toList.map (s!"( {·} )\n")))
  discard <| runOut "/bin/sh" (#["-c", "f=$1; shift; exec \"$@\" < \"$f\"", "sh",
    probeIn.toString, cc.toString, "-E", "-P", "-x", "c", "-", "-o", probeOut.toString] ++
    flags) (cwd := some lookupDir)
  let args := #["--same-macros", preFile, macrosFile.toString, "--unlisted",
    ",".intercalate unlistedMacros.toList, probeOut.toString]
  let out ← IO.Process.output { cmd := lister.toString, args }
  unless out.exitCode == 0 do
    error s!"verified_extern: the C unit `{n}` of `{mod}`: {out.stderr.trimAscii}"

module_data verified_extern.unit : FilePath

/-- The unit object of `mod` (the facet `verified_extern.unit`, which `verified_extern.o` fetches:
*The missing-facet diagnosis*, below), as its job is named: `<module>:verified_extern.o`. -/
def unitBuild (mod : Module) : FetchM (Job FilePath) := do
  -- 1. The compiler: the toolchain's own clang, which Lake uses when `LEAN_CC` is unset, and no
  -- variable that changes what it (or Lake's compile of the Lean-generated callers) does.
  if let some (v, x) ← compilerEnvSet? then
    error s!"verified_extern: `{v}` is set (`{x}`); it changes which C compiler runs or what it \
      does, and the `clang` level compiles with the Lean toolchain's own clang in a fixed \
      configuration only, so unset `{v}`"
  if let some why ← callerFlagProblem? mod then error s!"verified_extern: {why}"
  let lean ← getLeanInstall
  let pinnedCc := lean.sysroot / "bin" / "clang"
  if lean.customCc || lean.cc != pinnedCc then
    error s!"verified_extern: Lake's C compiler is `{lean.cc}`, not the toolchain's `{pinnedCc}`"
  let readJob ← (← cExe `verified_extern_c_read).exe.fetch
  let unitsJob ← (← cExe `verified_extern_c_units).exe.fetch
  let embedJob ← frontendEmbedJob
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
  let cPkgDir := (← cPackage).dir
  (((readJob.zipWith (·, ·) unitsJob).zipWith (·, ·) artsJob).zipWith (·, ·) embedJob).mapM
      fun (((reader, lister), arts), embed) => do
    -- 2. `--no-build`: the object is evidence only for the build that makes it.
    if ← getNoBuild then
      modify ({· with wantsRebuild := true})
      error s!"verified_extern: the `verified_extern.o` facet of `{mod.name}` runs on every build \
        and is never up to date; a build is required (without `--no-build`)"
    let version := ((← runOut lean.cc.toString #["--version"]).splitOn "\n").head!
    unless version.startsWith "clang version " do
      error s!"verified_extern: `{lean.cc} --version` gives `{version}`, not clang's"
    -- The module's directory holds only the facet's reports (`publishReport`), removed first so
    -- that a failed run leaves none. Everything the facet checks is this run's own (`privDir`):
    -- another build of the same module cannot replace a file between two of its steps.
    IO.FS.createDirAll dir
    for f in ["read.txt", "setup.json", "unit.json"] do removeIfThere (dir / f)
    let objRoot := mod.pkg.buildDir / "verified_extern" / "objects" / mod.name.toString
    let privDir := objRoot / s!"run-{← IO.Process.getPID}-{← IO.monoNanosNow}"
    -- What is published (*The handoff*): the object, and for `lvcc` its record and identity.
    let outDir := privDir / "out"
    IO.FS.createDirAll outDir
    let setupFile := privDir / "setup.json"
    let setup : Lean.ModuleSetup :=
      { name := mod.name, importArts := arts.foldl (fun m (n, a) => m.insert n a) {} }
    IO.FS.writeFile setupFile (Lean.toJson setup).compress
    publishReport privDir dir "setup.json" (Lean.toJson setup).compress
    let readArgs := #["--setup", setupFile.toString, mod.name.toString]
    -- The reader's report is kept (`read.txt`) for scripts/c-backend.sh, which checks the
    -- examples and the executable roots through this facet, on the same exact artifacts.
    let readOut ← IO.Process.output { cmd := reader.toString, args := readArgs, env }
    publishReport privDir dir "read.txt" (readOut.stdout ++ readOut.stderr)
    unless readOut.exitCode == 0 do
      error s!"verified_extern: the C reader rejected `{mod.name}`:\n{readOut.stdout}\
        {readOut.stderr}"
    let unitsFile := privDir / "units.json"
    let unitsArgs := #["--setup", setupFile.toString, "--lean-file", mod.leanFile.toString,
      "--cc", lean.cc.toString, mod.name.toString, unitsFile.toString]
    -- The frontend's probe of clang (`frontendMacroArgs` there) writes its headers under
    -- `XDG_CACHE_HOME`: this run's own.
    proc { cmd := lister.toString, args := unitsArgs,
           env := env.push ("XDG_CACHE_HOME", some (privDir / "xdg-units").toString) }
      (quiet := true)
    let recs ← match Lean.Json.parse (← IO.FS.readFile unitsFile) with
      | .ok (.arr rs) => pure rs
      | _ => error s!"verified_extern: cannot read {unitsFile}"
    let field (r : Lean.Json) (k : String) : JobM String :=
      match r.getObjValAs? String k with
      | .ok s => pure s
      | .error _ => error s!"verified_extern: {unitsFile}: a record has no `{k}`"
    let oFile := outDir / "verified_extern.o"
    let cFile := privDir / "unit.c"
    let mut syms := #[]
    let mut protos := ""
    -- The compilers the bindings select (`clang` or `lvcc`): one per unit.
    let mut compilers : Array String := #[]
    -- The unit, as `verified_extern_c_units` checked it and lists it (step 4).
    let mut unit? : Option Lean.Json := none
    for r in recs do
      let sym ← field r "symbol"
      syms := syms.push sym
      protos := protos ++ (← field r "cPrototype") ++ "\n"
      let c ← field r "compiler"
      unless compilers.contains c do compilers := compilers.push c
      let us := (r.getObjValAs? (Array Lean.Json) "units").toOption.getD #[]
      let some this := us[0]? | error s!"verified_extern: `{sym}` names no unit"
      match unit? with
      | none => unit? := some this
      | some u =>
        unless (← field u "const") == (← field this "const") do
          error s!"verified_extern: `{mod.name}` binds symbols of the units `{← field u "name"}` \
            and `{← field this "name"}`; milestone 1 allows one C unit per module"
    -- The compiler: `clang` unless every binding of the unit selects `lvcc` (milestone 1b).
    let compiler ← match compilers with
      | #[] => pure "clang"
      | #[c] =>
        unless c == "clang" || c == "lvcc" do
          error s!"verified_extern: `{mod.name}` selects the compiler `{c}`, which the C backend \
            does not have"
        pure c
      | cs => error s!"verified_extern: `{mod.name}` binds symbols of its C unit with the \
          compilers {cs.toList}; a unit is compiled by one compiler, so select the same one for \
          every binding of it"
    let lvcc := compiler == "lvcc"
    let pinRoot? : Option FilePath :=
      if mod.lib.name == lvccPinFixtureLib && mod.pkg.dir == cPkgDir then
        some (cPkgDir / ".lake" / "lean-cc-fixture")
      else none
    let leanCc? ← if lvcc then
        match ← pinnedLeanCc? cPkgDir pinRoot? with
        | .ok l => pure (some l)
        | .error e => error s!"verified_extern: `{mod.name}` selects the `lvcc` compiler, but {e}"
      else pure none
    -- The unit's bytes (`Included.source`), its logical name (`__FILE__`, `__BASE_FILE__`), the
    -- directory its quoted includes search first (that of its logical name, on the disk), and the
    -- name of the file `lean-cc` compiles (*The `lvcc` compiler*): the logical name's last part.
    let (n, source, logical, lookupDir) ← match unit? with
      | none => pure ("<none>", "/* no verified C unit */\n", "<none>", privDir)
      | some u => pure (← field u "name", ← field u "source", ← field u "main",
          (⟨← field u "lookupDir"⟩ : FilePath))
    let stagedName := (logical.splitOn "/").getLast!
    if lvcc && !stagedName.endsWith ".c" then
      error s!"verified_extern: the C unit `{n}` of `{mod.name}` is named `{logical}`; `lean-cc` \
        compiles a file named `<name>.c` only, so rename it"
    IO.FS.writeFile cFile source
    -- The frontend's own headers, written by the pinned `lean-cfront-embed headers` into this run's
    -- directory (step 4): each file's SHA-256 is the one it printed, and every read of
    -- `frontend/…` in the record has that digest. Published at a path the digests give, as the
    -- snapshot's line markers name it.
    let reads := match unit? with
      | some u => (u.getObjValAs? (Array Lean.Json) "reads").toOption.getD #[]
      | none => #[]
    let minimal := match unit? with
      | some u => (u.getObjValAs? Bool "minimalMath").toOption.getD false
      | none => false
    let feDir ← writeFrontendHeaders embed (privDir / "frontend") (objRoot / "frontend") reads n
      mod.name minimal
    let feReal ← IO.FS.realPath feDir
    -- The manifest's search list, macros and logical names, as clang flags (`manifestFlags`); a
    -- module with no unit has the toolchain's and the frontend's headers, for EmitC's declarations.
    let (roots, macroArgs) := match unit? with
      | some u => ((u.getObjValAs? (Array Lean.Json) "roots").toOption.getD #[],
          some ((u.getObjValAs? (Array String) "macroArgs").toOption.getD #[]))
      | none => (#[Lean.Json.mkObj [("name", "lean"), ("system", true), ("search", true),
            ("frontend", false), ("dir", (lean.includeDir).toString)],
          Lean.Json.mkObj [("name", "frontend"), ("system", true), ("search", true),
            ("frontend", true), ("dir", Lean.Json.null)],
          Lean.Json.mkObj [("name", "clang"), ("system", true), ("search", true),
            ("frontend", false), ("dir", (lean.includeDir / "clang").toString)]], none)
    let mFlags ← match manifestFlags roots macroArgs feReal logical with
      | .ok f => pure f
      | .error e => error s!"verified_extern: the C unit `{n}` of `{mod.name}`: {e}"
    -- EmitC's declarations of the bound symbols (`cPrototype`, verbatim), with the scalar types of
    -- the prototypes as the toolchain's clang defines them for the Lean-generated callers:
    -- `uint8_t` … `uint64_t` and `size_t` are clang's own predefined type macros
    -- (`__UINT8_TYPE__` … `__UINT64_TYPE__`, `__SIZE_TYPE__`, which its `<stdint.h>` and
    -- `<stddef.h>` typedef them to), so the declarations read no header and declare no type, only
    -- prototypes of builtin types. They are preprocessed apart from the unit (step 5), with
    -- clang's own macros, independently of the manifest, so they change nothing in the unit's own
    -- preprocessing; and, declaring no typedef, they cannot clash with the unit's headers (the C
    -- library's `<stdint.h>` defines `int_fast16_t` and the like otherwise than clang's), while the
    -- unit's definition must still be compatible with each prototype, which comes first
    -- (`-Wmissing-prototypes`). (Not `lean.h`, as the Lean-generated callers have: its macros
    -- would reach the unit's conditionals, and its definitions would clash with a unit's own
    -- `#include <lean/lean.h>`.)
    let declsHead := "#define uint8_t __UINT8_TYPE__\n#define uint16_t __UINT16_TYPE__\n\
      #define uint32_t __UINT32_TYPE__\n#define uint64_t __UINT64_TYPE__\n\
      #define size_t __SIZE_TYPE__\n"
    -- At a path its bytes give (`publishInput`): its name is in the snapshot's line markers.
    let declsFile ← publishInput (objRoot / "decls") (privDir / "decls") "decls.h"
      (declsHead ++ protos).toUTF8
    -- 5. Preprocess, then compile that snapshot. The toolchain's C flags (`lean.ccFlags`: its
    -- sysroot, `-nostdinc`, but none of its search directories), as Lake compiles the
    -- Lean-generated callers; then the manifest's (`manifestFlags`), the pinned flags and the
    -- warning policy (in both passes, so a `#warning` fails); EmitC's declarations first. Clang
    -- reads the unit from its standard input, run from `lookupDir`, so quoted includes resolve
    -- exactly as for the frontend, and no staged copy shadows a sibling.
    -- `-Wdate-time` refuses `__DATE__`, `__TIME__` and `__TIMESTAMP__`: their expansion changes
    -- between builds (and between the two passes below), and is the manifest's fixed text for the
    -- frontend, so a unit may not use them.
    let flags := toolchainFlags lean.ccFlags ++ mFlags ++ pinnedFlags ++
      #["-Wall", "-Wmissing-prototypes", "-Wdate-time", "-Werror"]
    -- Two passes, each alone: the unit (from its standard input, run in `lookupDir`) and the
    -- declarations (`declsFile`). The snapshot compiled is the declarations' output, then the
    -- unit's, byte for byte: the unit's preprocessing is the one whose reads are checked against
    -- the record, with nothing of the declarations in it.
    -- The declarations: clang's own macros, as for the Lean-generated callers, and no search
    -- directory (they read no header), so the unit's manifest cannot change the types of EmitC's
    -- prototypes.
    let declFlags := toolchainFlags lean.ccFlags ++ pinnedFlags ++
      #["-Wall", "-Wmissing-prototypes", "-Wdate-time", "-Werror"]
    let preprocess := preprocessApart lean.cc flags declFlags cFile declsFile lookupDir privDir
    let (declsI, unitI, declsD, unitD) ← preprocess "0"
    -- The files the unit reads are exactly those its record pins, each with the record's SHA-256
    -- (`readsProblem?`), and its preprocessed tokens are the frontend's (`--same-tokens`: so
    -- every conditional, query and expansion went the frontend's way), with no pragma but the
    -- toolchain's inert ones, no universal character name and no builtin outside
    -- `clangBuiltins`.
    if let some u := unit? then
      checkReads (privDir / "unit0.d") lookupDir reads feReal n mod.name
      let feText := (u.getObjValAs? String "frontendText").toOption.getD ""
      let sameArgs := #["--same-tokens", feText, (privDir / "unit0.i").toString, "--builtins",
        ",".intercalate clangBuiltins]
      let same ← IO.Process.output { cmd := lister.toString, args := sameArgs }
      unless same.exitCode == 0 do
        error s!"verified_extern: the C unit `{n}` of `{mod.name}`: {same.stderr.trimAscii}"
      checkMacros lean.cc flags lister lookupDir privDir
        ((u.getObjValAs? String "predefinesFile").toOption.getD "") n mod.name
    let iFile := privDir / "unit.i"
    IO.FS.writeBinFile iFile (declsI ++ unitI)
    -- The `lvcc` part of the record (`unit.json`), what the trace mixes in, the snapshot lean-cc
    -- compiled, and the text anchor the object may have.
    let mut lvccJson : Array (String × Lean.Json) := #[]
    let mut lvccTrace := Hash.nil
    let mut lvccSnap : Option ByteArray := none
    let mut lvccAnchor : Option String := none
    let mut lvccRecSha := ""
    let mut lvccIdSha := ""
    match leanCc? with
    | none =>
      -- No declaration or label of a builtin's name (`builtinPrefixes`), on clang's AST: clang
      -- would call the unit's function and lean-c-frontend's elaboration the builtin.
      if unit?.isSome then
        let decls ← unitReservedDecls mod.name n lean.cc flags iFile privDir
        if let some d := decls.find? (fun d => builtinPrefixes.any (d.startsWith ·)) then
          error s!"verified_extern: the C unit `{n}` of `{mod.name}` declares `{d}` (a \
            declaration or a label), a builtin's name; a unit may name a builtin only to call it, \
            since clang would take the unit's declaration and lean-c-frontend the builtin"
      discard <| runOut lean.cc.toString (#["-c", "-x", "cpp-output", iFile.toString, "-o",
        oFile.toString] ++ flags) (cwd := some privDir)
    | some leanCc =>
      let r ← lvccCompile mod.name n leanCc lean.cc flags objRoot privDir outDir oFile iFile
        stagedName
      lvccJson := r.json; lvccTrace := r.trace; lvccSnap := some r.snap
      lvccAnchor := some r.anchor; lvccRecSha := r.recSha
      lvccIdSha := r.idSha
    -- 6. The symbols.
    if let some p ← objectProblem? mod.name oFile syms lvccAnchor then
      error s!"verified_extern: {p}"
    -- 7. The source scan, on the same snapshot.
    if unit?.isSome then
      let bad (why : String) : JobM Unit :=
        error s!"verified_extern: the C unit `{n}` of `{mod.name}` uses {why}; a unit may not use \
          line directives, assembler labels, `asm`, pragmas, source-location builtins, attributes \
          that alias, weaken or rename symbols or run code at startup, or text the scan cannot \
          read as clang does"
      if let some why := lexProblem? source then bad why
      -- The files clang read, physically, by their real paths: each is read once (`headers`), and
      -- its bytes are the ones checked.
      let sysroot := (← IO.FS.realPath lean.sysroot).toString ++ "/"
      let feRoot := feReal.toString ++ "/"
      let deps := (depFiles declsD ++ depFiles unitD).filter (· != "-")
      -- The real paths of the files the record reads through a system root (`system`, from
      -- `verified_extern_c_units`): a machine root's, such as the C library's `usr`. Their raw
      -- text is scanned at the system level (`lexProblem? … true`: of the directives, line
      -- directives only, since glibc's `sys/cdefs.h` spells `_Pragma` in macros, and system
      -- headers use `#include_next`; non-ASCII in comments only), as the raw query scan
      -- skips them (`VerifiedExternC.Units.systemRoot`): what else they can change reaches the
      -- checks after expansion. Their lines in the snapshot are still scanned (`sourceProblem?`),
      -- which the line-directive scan keeps sound. A file also read through a user root is
      -- scanned strictly. The toolchain's headers and the frontend's are system headers too.
      let disk (r : Lean.Json) : Option String :=
        (r.getObjVal? "at").toOption.bind (·.getObjValAs? String "disk" |>.toOption)
      let isSystem (r : Lean.Json) := (r.getObjValAs? Bool "system").toOption.getD false
      let userReads := reads.filterMap fun r => if isSystem r then none else disk r
      let systemReads := (reads.filterMap fun r => if isSystem r then disk r else none).filter
        (!userReads.contains ·)
      let mut read : Array FilePath := #[]
      let mut headers : Array (FilePath × ByteArray) := #[]
      for d in deps do
        let real ← IO.FS.realPath (lookupDir / d)
        -- Two levels, and no file skipped: a system header (the toolchain's, the frontend's, or
        -- one read through a system root only) is scanned at the system level, every other file
        -- (the unit's own headers, the facet's declarations) strictly.
        let sysLevel := real.toString.startsWith sysroot || real.toString.startsWith feRoot ||
          systemReads.contains real.toString
        let bytes ← IO.FS.readBinFile real
        match String.fromUTF8? bytes with
        | none => bad s!"the header `{d}`, which is not UTF-8"
        | some text =>
          if let some why := lexProblem? text sysLevel then
            bad s!"{why}, in `{d}`"
        headers := headers.push (real, bytes)
        read := read.push real
      -- The same bytes are the ones clang preprocessed: a second pass gives the same snapshot and
      -- the same files, and the headers still hold the bytes checked. (A header changed during
      -- the first pass changes the second pass's output; one changed after it is seen when it is
      -- read again. What remains is a change made and undone within the second pass.)
      let (declsI2, unitI2, declsD2, unitD2) ← preprocess "2"
      unless (← IO.FS.readBinFile iFile) == declsI2 ++ unitI2 && declsI2 == declsI &&
          unitI2 == unitI && declsD2 == declsD && unitD2 == unitD do
        bad "headers that changed while the facet read them"
      -- For `lvcc`, the snapshot lean-cc compiled is the one scanned.
      if let some snap := lvccSnap then
        unless (← IO.FS.readBinFile iFile) == snap do
          bad "a snapshot that changed while the facet read it"
      for (real, bytes) in headers do
        unless (← IO.FS.readBinFile real) == bytes do
          bad s!"the header `{real}`, which changed while the facet read it"
      -- Each marker's file, by its real path, must be one of them.
      let pp ← IO.FS.readFile iFile
      let mut files := #[]
      for m in markerFiles pp do
        if m.startsWith "<" || files.any (·.1 == m) then continue
        let real? : Option FilePath ←
          try some <$> IO.FS.realPath (lookupDir / m) catch _ => pure none
        if let some real := real? then
          if read.contains real then
            -- A system header: the toolchain's or the frontend's, or one the record read through
            -- a system root only; the unit (`<stdin>`), the declarations and every other file are
            -- user files.
            let sys := real.toString.startsWith sysroot || real.toString.startsWith feRoot ||
              systemReads.contains real.toString
            files := files.push (m, sys)
      -- The include structure the markers give, in each pass apart (`markerProblem?`).
      for (what, text) in [("the declarations' preprocessing", declsI), ("the unit's", unitI)] do
        match String.fromUTF8? text with
        | none => bad s!"{what}, which is not UTF-8"
        | some t =>
          if let some why := markerProblem? t (files.push ("<stdin>", false)) then
            bad s!"{why}, in {what}"
      if let some why := sourceProblem? pp files then bad why
    -- 8. The record the image check reads (`unit.json`): the object's digest, its verified
    -- symbols, and the unit's identity hash, logical name, manifest and expected record (with its
    -- SHA-256).
    let bytes ← IO.FS.readBinFile oFile
    let unitJson ← match unit? with
      | some u => do
        let recFile ← field u "record"
        pure #[Lean.Json.mkObj [("name", n), ("sourceHash", ← field u "sourceHash"),
          ("kind", ← field u "kind"), ("main", logical), ("manifest", ← field u "manifestPath"),
          ("record", recFile), ("recordSha256", ← sha256File recFile)]]
      | none => pure #[]
    -- For `lvcc`, also the pinned lean-cc, the AST record and its digests (*The `lvcc` compiler*).
    -- The handoff: `outDir`, published under the digest of the record with its paths relative to
    -- the publication (`render "<publication>"`), so that each distinct record has its own
    -- directory; the record written (`unitText`) names the published paths.
    let objSha ← sha256File oFile
    let render (base : String) : String :=
      let mv (p : String) : String := p.replace outDir.toString base
      let lvccAt : List (String × Lean.Json) := lvccJson.toList.map fun (k, v) => match v with
        | .str p => (k, .str (mv p))
        | .arr xs => (k, .arr (xs.map fun x => match x with | .str p => .str (mv p) | x => x))
        | _ => (k, v)
      let fields : List (String × Lean.Json) := [("schema", unitSchema),
        ("module", mod.name.toString), ("object", base ++ "/verified_extern.o"),
        ("sha256", objSha), ("symbols", Lean.toJson syms), ("units", Lean.Json.arr unitJson),
        ("compiler", compiler), ("clang", version)]
      let fields := fields ++ (if lvcc then [("lvcc", Lean.Json.mkObj lvccAt)] else [])
      (Lean.Json.mkObj fields).pretty ++ "\n"
    let keyFile := privDir / "unit.key.json"
    IO.FS.writeFile keyFile (render "<publication>")
    let key := ((← sha256File keyFile).take 32).toString
    let final : FilePath := objRoot / key
    let unitText := render final.toString
    IO.FS.writeFile (outDir / "unit.json") unitText
    -- A directory of the same key, published by another run, holds the same record, object, AST
    -- record and identity.
    let same : JobM Bool := do
      unless (← IO.FS.readFile (final / "unit.json")) == unitText do return false
      unless (← sha256File (final / "verified_extern.o")) == objSha do return false
      if lvcc then
        unless (← sha256File (final / "verified_extern.o.vcc.json")) == lvccRecSha do return false
        return (← sha256File (final / "identity.json")) == lvccIdSha
      return true
    unless ← final.pathExists do
      discard <| (do IO.FS.rename outDir final; pure true) <|> pure false
    unless (← final.pathExists) && (← same <|> pure false) do
      error s!"verified_extern: {final} does not hold the object (and record) its name gives; \
        remove it and build again"
    publishReport privDir dir "unit.json" unitText
    IO.FS.removeDirAll privDir
    setTrace (.ofHash ((Hash.ofByteArray bytes).mix (Hash.ofString version) |>.mix lvccTrace
      |>.mix (Hash.ofString key))
      s!"verified_extern object of {mod.name}, by {if lvcc then "lean-cc" else version}")
    return final / "verified_extern.o"

@[«module_facet»] abbrev verifiedExternUnit_modFacet : ModuleFacetDecl :=
  .mk (Module.facetKind ++ `verified_extern.unit) <| mkFacetJobConfig fun mod =>
    withRegisterJob (mod.facet `verified_extern.o |>.key.toSimpleString) (unitBuild mod)

/-- The first of the link arguments `args` that would export the symbols of the objects linked
(or that this check cannot read), if one does: `-rdynamic`, `-shared`, a response file, a clang
configuration file (`--config`, `--config=…`, `--config-system-dir=…`, `--config-user-dir=…`,
whose options clang reads after this check), and, as a linker argument (`-Wl,…`, or after
`-Xlinker`), `-E`, `--export-dynamic`, `-shared`, `-Bshareable`, a dynamic list, an
exported-symbol list, a version script or a response file. -/
def exportingLinkArg? (args : Array String) : Option String := Id.run do
  let driver := ["-rdynamic", "-shared", "--shared", "-export-dynamic", "--export-dynamic"]
  let driverPrefixes := ["@", "--config"]
  let linker := ["-E", "--export-dynamic", "-export-dynamic", "-shared", "--shared", "-Bshareable"]
  let linkerPrefixes := ["--dynamic-list", "-dynamic-list", "--export-dynamic-symbol",
    "-export-dynamic-symbol", "--version-script", "-version-script", "@"]
  let bad (t : String) := linker.contains t || linkerPrefixes.any (t.startsWith ·)
  let mut i := 0
  while i < args.size do
    let a := args[i]!
    if driver.contains a || driverPrefixes.any (a.startsWith ·) then return some a
    if a.startsWith "-Wl," then
      if ((a.drop 4).toString.splitOn ",").any bad then return some a
    if a == "-Xlinker" then
      if let some t := args[i+1]? then
        if bad t then return some s!"-Xlinker {t}"
      i := i + 1
    i := i + 1
  return none

/-- Why the fetch of an `lvcc` unit object from the build key `parent` (the facet that fetched it,
`none` for a target of the command line, or the image check's) is refused, if it is: only Lake's
own link of an executable (`linkInfoNoExport`) whose own link arguments export nothing
(`exportingLinkArg?`) and which links no shared library (`moreLinkLibs`) may take it, or the
image check, which links it itself. Refused: a library's archive (`static`: it cannot record how
it will be linked, and an executable with `supportInterpreter` can link it through
`moreLinkObjs`) and its archive for exported links (`static.export`), its shared library
(`shared`), a module's (`dynlib`, for `precompileModules` and `--load-dynlib`), the link of a root
with exported symbols (`linkInfoExport`: `supportInterpreter`, or a shared library), and every
other fetch. -/
def lvccFetchProblem? (parent : Option BuildKey) : FetchM (Option String) := do
  let ws ← getWorkspace
  let some parent := parent | return none
  match parent with
  | .facet (.packageTarget _ lib) f =>
    if f == LeanLib.staticFacet then
      return some s!"the archive `{lib}:static`, which cannot record how it will be linked (an \
        executable with `supportInterpreter` can link it through `moreLinkObjs`, with exported \
        symbols)"
    if f == LeanLib.sharedFacet then
      return some s!"the shared library of `{lib}` (`{lib}:shared`), which would export them"
    if f == LeanLib.staticExportFacet then
      return some s!"the archive `{lib}:static.export`, of objects for links with exported symbols"
  | .facet (.packageModule pkg m) f =>
    if f == Module.dynlibFacet then
      return some s!"the shared library of the module `{m}` (`{m}:dynlib`, which Lake builds for \
        `precompileModules` and `--load-dynlib`), which would export them"
    if f == Module.linkInfoExportFacet then
      return some s!"the link of `{m}` with exported symbols (an executable with \
        `supportInterpreter`, which Lake links with `-rdynamic`, or a shared library)"
    if f == Module.linkInfoNoExportFacet then
      let some p := ws.packages.find? (·.keyName == pkg) | return some s!"the link of `{m}`"
      let some root := (p.leanExes.findSome? (·.isRoot? m)) <|> p.findModule? m
        | return some s!"the link of `{m}`"
      if let some a := exportingLinkArg? (root.lib.weakLinkArgs ++ root.lib.linkArgs) then
        return some s!"the link of `{m}`, whose link argument `{a}` exports its symbols (or may)"
      -- The link's shared libraries (`moreLinkLibs` of the root's library and of every imported
      -- module's, as `recComputeModuleLinkInfo` collects them): the linker exports a definition
      -- that one of them refers to, without `-rdynamic`.
      let imps ← (← root.transImports.fetch).await
      if !root.lib.moreLinkLibs.isEmpty || imps.any (!·.lib.moreLinkLibs.isEmpty) then
        return some s!"the link of `{m}`, which links shared libraries (`moreLinkLibs`), to which \
          the linker exports the symbols they refer to"
      return none
  | _ => pure ()
  return some s!"`{parent}`, which is not Lake's own link of an executable"

/-- The facet `verified_extern.o`, which a library lists in its native facets: the unit object
(`verified_extern.unit`, built once per build), after a check of the fetch itself, which is why it
is not memoized: Lake fetches the native facets of a library's modules for every archive, shared
library and link it computes, and only the fetch tells which one. An `lvcc` unit is refused but
for Lake's own link of an executable without exported symbols (`lvccFetchProblem?`; *The `lvcc`
compiler*, *Dynamic exports*). These guards are best-effort: the authoritative check of the link
is the image check's. -/
def unitObject (mod : Module) : FetchM (Job FilePath) := do
  let job ← (mod.facet `verified_extern.unit).fetch
  let some what ← lvccFetchProblem? ((← getCallStack).drop 1 |>.head?) | return job
  job.mapM (sync := true) fun o => do
    let recText ← IO.FS.readFile ((o.parent.getD ".") / "unit.json")
    let compiler := match Lean.Json.parse recText with
      | .ok j => (j.getObjValAs? String "compiler").toOption.getD "?"
      | .error _ => "?"
    if compiler != "clang" then
      error s!"verified_extern: the unit of `{mod.name}` is compiled by lean-cc (`{compiler}`), \
        which cannot give its verified symbols hidden visibility, but it is fetched for {what}; \
        an `lvcc` unit is linked only by Lake's own link of an executable without exported \
        symbols, or by the image check, so link it that way, or select `clang`"
    return o

module_data verified_extern.o : FilePath

@[«module_facet»] abbrev verifiedExternO_modFacet : ModuleFacetDecl :=
  .mk (Module.facetKind ++ `verified_extern.o) <| mkFacetJobConfig (memoize := false) unitObject

/-! ## The missing-facet diagnosis

A library whose modules have C bindings must list `verified_extern.o` among its native facets.
Without it, nothing of this package runs for the library, and the bindings' symbols are undefined
when an executable that imports it is linked (or, worse, defined by something else). A dependency
cannot add a facet to its consumer, so, as `asm_extern` does, `VerifiedExternC`'s own native facets
are `verified_extern.facetcheck` and `verified_extern.facetcheck.export`: each returns Lake's C
object of the module (`Module.oFacet` and `Module.oExportFacet`, the defaults, the same job and
path), and for `VerifiedExternC.Backend`, which every module with a C binding imports (the backend's
registration is there), when Lake fetches it to compute the link of a module `R`
(`Module.linkInfoExport`, `Module.linkInfoNoExport`), it first checks `R` and every module it
imports: a module that imports `VerifiedExternC.Backend` and whose library's (or executable's)
native facets omit `verified_extern.o` must hold no manifest of a C binding. Otherwise the link
fails before the linker runs, with the lines to add to the lakefile. Unlike `asm_extern`'s, the
diagnosis does not ask whether another module calls the binding: the image check requires the
unit object of every linked binding, so any such module is refused.

This is a diagnosis only: it can fail a build but accepts nothing, and the image check treats the
two facets as the C objects they return (and refuses a linked binding without its unit object by
itself). A library-only build can still succeed with the facet missing (PLAN.md, *Freeze, manifest
and build*). -/

/-- The name of the facet, as a library's `nativeFacets` lists it. -/
def unitFacet : Lean.Name := `module.verified_extern.o

/-- Why the module `m` of the package `p` does not name one target, if it does not: Lake keys a
module by its package and name only, so when two executables of `p` share the root `m`, or `m` is
the root of an executable and a module of a library, Lake computes one link of `m` for all of them,
with the native facets of one, and neither the diagnosis nor the image check can tell which target
is linked. Such roots are refused. -/
def rootAmbiguity? (p : Package) (m : Lean.Name) : Option String :=
  let exes := p.leanExes.filter (·.config.root == m)
  let libs := p.leanLibs.filter (·.findModule? m |>.isSome)
  if exes.size + libs.size > 1 && exes.size > 0 then
    some s!"the module `{m}` of package `{p.baseName}` is the root of the executables \
      {exes.toList.map (·.name)} and a module of the libraries {libs.toList.map (·.name)}; Lake \
      links it once for all of them, so verified_extern cannot tell which target's native facets \
      apply: give each executable a root of its own"
  else none

/-- The module whose link computation this facet is fetched for: the root `R` and whether Lake
links it with exported symbols, if the fetch comes directly from `R`'s `linkInfoExport` or
`linkInfoNoExport` facet (as in `recComputeModuleLinkInfo`). -/
def linkRoot? : FetchM (Option (Module × Bool)) := do
  let ws ← getWorkspace
  -- The innermost key is this facet's own; the next is the facet that fetched it.
  let some parent := (← getCallStack).drop 1 |>.head? | return none
  let .facet (.packageModule pkg m) f := parent | return none
  unless f == Module.linkInfoExportFacet || f == Module.linkInfoNoExportFacet do return none
  let some p := ws.packages.find? (·.keyName == pkg) | return none
  if let some why := rootAmbiguity? p m then error s!"verified_extern: {why}"
  let root? := (p.leanExes.findSome? (·.isRoot? m)) <|> p.findModule? m
  return root?.map (·, f == Module.linkInfoExportFacet)

/-- The C bindings of a module, from the manifests in the `.olean` parts of its build result `a`:
each declaration with its symbol; with `lvccOnly`, those whose manifest selects `lvcc` only. -/
def cBindingsOf (a : ModuleOutputArtifacts) (lvccOnly := false) :
    IO (Array (Lean.Name × String)) := do
  let parts := match a.oleanServer?, a.oleanPrivate? with
    | some s, some p => #[a.olean.path, s.path, p.path]
    | _, _ => #[a.olean.path]
  let mut out := #[]
  for (md, _) in ← Lean.readModuleDataParts parts do
    for c in md.constants do
      let .str d "_vx_manifest" := c.name | continue
      let some (.lit (.strVal text)) := c.value? | continue
      let some j := (Lean.Json.parse text).toOption | continue
      let backend := (j.getObjVal? "backend").toOption.map (·.compress)
      unless backend == some "[\"VerifiedExternC\",\"c\"]" ||
        backend == some "[\"VerifiedExternC\",\"cFrom\"]" do continue
      if lvccOnly && (j.getObjVal? "compiler").toOption.map (·.compress) != some "[\"lvcc\"]" then
        continue
      let sym := ((j.getObjValAs? String "symbol").toOption).getD "?"
      unless out.any (·.1 == d) do out := out.push (d, sym)
  return out

/-- The error for the modules `bad` (each with its bindings) of the link of `root`. -/
def missingFacetMessage (root : Module) (bad : Array (Module × Array (Lean.Name × String))) :
    String := Id.run do
  let sameLib (a b : LeanLib) := a.pkg.dir == b.pkg.dir && a.name == b.name
  let exeOf (m : Module) : Option LeanExe := (m.pkg.findLeanExe? m.lib.name).filter
    (·.root.name == m.name)
  let linked := match exeOf root with
    | some exe => s!"the executable `{exe.name}`"
    | none => s!"the link of `{root.name}`"
  let mut libs : Array LeanLib := #[]
  for (m, _) in bad do
    unless libs.any (sameLib · m.lib) do libs := libs.push m.lib
  let mut msgs : Array String := #[]
  for lib in libs do
    let mine := bad.filter (sameLib ·.1.lib lib)
    let mods := ", ".intercalate <| mine.toList.map fun (m, _) => s!"`{m.name}`"
    let syms := mine.foldl (fun acc (_, ds) => acc ++ ds.map (·.2)) #[]
    let symText := ", ".intercalate <| (syms.toList.take 3).map (s!"`{·}`")
    let symText := symText ++ (if syms.size > 3 then ", …" else "")
    let has := if mine.size == 1 then "has" else "have"
    let (kind, exe?) := match mine[0]?.bind (exeOf ·.1) with
      | some e => ("executable", some e)
      | none => ("library", none)
    let custom := (lib.nativeFacets true).map (·.name) != #[Module.oExportFacet] ||
      (lib.nativeFacets false).map (·.name) != #[Module.oFacet]
    let file := lib.pkg.relConfigFile
    let msg := s!"verified_extern: {mods} {has} C bindings ({symText}), but the {kind} \
      `{lib.name}` (package `{lib.pkg.baseName}`) does not compile their units: its \
      `nativeFacets` do not include the facet `verified_extern.o`, so {linked} would not link \
      their C code. "
    let advice := if file.extension == some "toml" then
        s!"A `lakefile.toml` cannot add the facet: replace {file} by a `lakefile.lean` that \
          declares the {kind} with these lines:"
      else
        s!"Add to {file}" ++ (if custom then ", keeping the facets the {kind} already lists:"
          else s!", keeping the {kind}'s other fields:")
    let decl := if exe?.isSome then s!"lean_exe {lib.name}" else s!"lean_lib {lib.name}"
    msgs := msgs.push <| msg ++ advice ++ s!"\n\nmodule_data verified_extern.o : FilePath\n\n\
      {decl} where\n  nativeFacets := fun shouldExport =>\n    \
      #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]\n\n\
      (The `module_data` line goes once in the lakefile, before the {kind}. The {kind} also needs \
      the replay of its manifests' expected records in its `extraDepTargets`, a `cRecords` \
      target: see the consumer setup in verified_extern's `c/lakefile.lean`.)"
  return "\n\n".intercalate msgs.toList

/-- The check of the link of `root` (see above). With exported symbols (`shouldExport`: an
executable with `supportInterpreter`, whose link adds `-rdynamic`, or a shared library), it also
refuses an `lvcc` binding of any module of the link: `lean-cc` cannot give it hidden visibility, so
the link would export it (*The `lvcc` compiler*, *Dynamic exports*). -/
def missingFacetJob (root : Module) (shouldExport : Bool) : FetchM (Job Unit) := do
  let imps ← (← root.transImports.fetch).await
  let mut jobs := #[]
  for m in #[root] ++ imps do
    let hasFacet := (m.nativeFacets shouldExport).any (·.name == unitFacet)
    if hasFacet && !shouldExport then continue
    let mi ← (← m.transImports.fetch).await
    unless mi.any (·.name == `VerifiedExternC.Backend) do continue
    jobs := jobs.push <| (← m.elabArts.fetch).map (sync := true) (m, hasFacet, ·)
  (Job.collectArray jobs).mapM fun arts => do
    let mut bad := #[]
    let mut exported := #[]
    for (m, hasFacet, a) in arts do
      unless hasFacet do
        let bs ← cBindingsOf a
        unless bs.isEmpty do bad := bad.push (m, bs)
      if shouldExport then
        for (d, sym) in ← cBindingsOf a (lvccOnly := true) do
          exported := exported.push s!"`{d}` (`{sym}`, in `{m.name}`)"
    unless bad.isEmpty do error (missingFacetMessage root bad)
    unless exported.isEmpty do
      error s!"verified_extern: the link of `{root.name}` exports its symbols (an executable with \
        `supportInterpreter`, which Lake links with `-rdynamic`, or a shared library), but \
        {", ".intercalate exported.toList} {if exported.size == 1 then "is an" else "are"} `lvcc` \
        binding{if exported.size == 1 then "" else "s"}: lean-cc cannot give its symbol hidden \
        visibility, so the link would export it; link it into an executable without \
        `supportInterpreter`, or select `clang`"

/-- The facets `verified_extern.facetcheck` and `verified_extern.facetcheck.export`. -/
def facetCheck (exported : Bool) (mod : Module) : FetchM (Job FilePath) := do
  let oJob ← if exported then mod.oExport.fetch else mod.o.fetch
  unless mod.name == `VerifiedExternC.Backend do return oJob
  let some (root, shouldExport) ← linkRoot? | return oJob
  let check ← withRegisterJob s!"{root.name}:verified_extern.facetcheck" <|
    missingFacetJob root shouldExport
  return oJob.zipWith (fun o _ => o) check

-- Not memoized: each link computation that fetches them runs its own check.
@[«module_facet»] abbrev facetcheck_modFacet : ModuleFacetDecl :=
  .mk (Module.facetKind ++ `verified_extern.facetcheck) <|
    mkFacetJobConfig (memoize := false) (facetCheck false)

@[«module_facet»] abbrev facetcheckExport_modFacet : ModuleFacetDecl :=
  .mk (Module.facetKind ++ `verified_extern.facetcheck.export) <|
    mkFacetJobConfig (memoize := false) (facetCheck true)

/-! ## The image check (PLAN.md, *Merged image check and replay*)

`lake run verified_extern_imagecheck EXE…`, for each executable of the workspace:
1. builds what `EXE` links, so that the `verified_extern.o` facet of every linked module runs,
   with all its checks, in this invocation; refuses a compiler-affecting variable or a caller flag
   outside the allowlist, as the facet does, any consumer link argument (`moreLinkArgs`,
   `weakLinkArgs`: the link profile is this driver's own), and a root that Lake links for more than
   one target (`rootAmbiguity?`);
2. classifies Lake's link inputs: each must be the result of a native facet of a linked module in
   this build, either its C object (a caller) or its `verified_extern.o` (a unit object, with the
   facet's record `unit.json` beside it); `moreLinkObjs`, extern libraries and any other input are
   refused;
3. takes the SHA-256 of every artifact of the linked modules (their `.olean` and `.ir` parts),
   which the checker requires again at the end and the record holds; elaborates each linked module
   again from its source with the exact artifacts of its imports and Lake's setup for this build
   (its `setup` facet), running `leanir` after it where Lake postpones code generation
   (`compiler.postponeCompile`), and requires the same `.olean` parts, `.ir` parts and C file, so
   the C the callers are compiled from is Lean's output for the very `.olean` the reader checks;
   then runs the C reader on the executable's root with the exact artifacts (`--setup`), which
   checks every binding of every linked module and the extern hygiene of all of them, and lists
   every binding (`verified_extern_c_units --all`): the image's inventory;
4. compiles each linked module's C file again, with the toolchain's C compiler and Lake's
   arguments for it, and requires the result to be byte-identical to the caller object that is
   linked, as `asm_extern`'s image check does (the object records the base name of the C file it
   was compiled from: the build directory's `<module>.c` or the artifact cache's `<hash>.c`, so both
   names are tried; an object built with `-g` elsewhere records other paths and is refused, so
   rebuild it here); the request pins the digest of each recompilation;
5. writes the request and runs `verified_extern_c_imagecheck` on it, which audits the unit objects
   against their records and the inventory, performs the link itself from the checked objects and
   the toolchain's own flags (which it derives itself from the toolchain it was built with, and
   requires the request to name) in the checked link profile (`-Wl,-z,now`, and
   `-Wl,--no-gc-sections` last), audits every input the linker consumed, and only then writes
   `image.json` and publishes it with the checked image (`VerifiedExternCTools/ImageCheck.lean`).

The checked image is `.lake/build/verified_extern/image/<package>/<exe>/elf/<file>`, not the file
Lake links; ship that copy. The checker can be run again on the saved `request.json` without a
build (`verified_extern_c_imagecheck <request.json>`), which re-audits the same files: the tampered
object fixture (scripts/c-image.sh) does that, since this script's build would compile the object
again. -/

/-- The checker run by `verified_extern_imagecheck`. -/
lean_exe verified_extern_c_imagecheck where
  root := `VerifiedExternCTools.ImageCheck

/-- The replay of one module, run by `verified_extern_replay`. -/
lean_exe verified_extern_c_replay where
  root := `VerifiedExternCTools.Replay

/-- A path component for `s`: `/`, `%` and `\` are escaped (as `%` and the code point), and so are
`.` and `..`, so that distinct strings give distinct components. -/
def escapeComponent (s : String) : String :=
  if s == "." || s == ".." then s.foldl (fun acc c => acc ++ s!"%{c.toNat}") ""
  else s.foldl (fun acc c =>
    if c == '/' || c == '%' || c == '\\' then acc ++ s!"%{c.toNat}" else acc.push c) ""

/-- The image check's directory for the executable `exe`. -/
def imageDir (ws : Workspace) (exe : LeanExe) : FilePath :=
  ws.root.buildDir / "verified_extern" / "image" / escapeComponent exe.pkg.baseName.toString /
    escapeComponent exe.name.toString

def resolveExe (ws : Workspace) (t : String) : Except String LeanExe :=
  match ws.findLeanExe? t.toName with
  | some exe => pure exe
  | none => throw s!"no executable `{t}` in the workspace"

/-- The identity of the toolchain, which the image record holds and the replay requires. -/
def toolchainJson (lean : LeanInstall) : Lean.Json :=
  Lean.Json.mkObj [("githash", lean.githash), ("sysroot", lean.sysroot.toString)]

/-- The C object facets: Lake's, and this package's `verified_extern.facetcheck`, which returns
Lake's (*The missing-facet diagnosis*). With `-DLEAN_EXPORTING` or without. -/
def cExportFacets : Array Lean.Name := #[Module.oFacet, Module.oExportFacet, Module.coFacet,
  Module.coExportFacet, `module.verified_extern.facetcheck,
  `module.verified_extern.facetcheck.export]

def cNoExportFacets : Array Lean.Name := #[Module.oNoExportFacet, Module.coNoExportFacet]

/-- Run `cmds`, at most `n` at a time; their outputs, in order. -/
def runPool (n : Nat) (cmds : Array IO.Process.SpawnArgs) :
    IO (Array (Except IO.Error IO.Process.Output)) := do
  let next ← IO.mkRef 0
  let worker : IO (Array (Nat × Except IO.Error IO.Process.Output)) := do
    let mut done := #[]
    repeat
      let i ← next.modifyGet fun i => (i, i + 1)
      let some c := cmds[i]? | break
      done := done.push (i, ← (IO.Process.output c).toBaseIO)
    return done
  let tasks ← (List.range (max 1 (min n cmds.size))).toArray.mapM fun _ =>
    IO.asTask worker (prio := .dedicated)
  let mut out : Array (Option (Except IO.Error IO.Process.Output)) := cmds.map fun _ => none
  for t in tasks do
    for (i, r) in ← IO.ofExcept t.get do
      out := out.set! i (some r)
  return out.map (·.getD (.error (.userError "verified_extern: a command was not run")))

/-- The number of processes the image check and the replay run at a time: `LEAN_NUM_THREADS` if
it is set, else `nproc`. -/
def parallelism : IO Nat := do
  if let some n := (← IO.getEnv "LEAN_NUM_THREADS").bind (·.toNat?) then return max 1 n
  let out ← IO.Process.output { cmd := "nproc" }
  return max 1 ((out.stdout.trimAscii.toString.toNat?).getD 1)

/-- Steps 1–4 of the image check of `exe`, into `dir`: the request's path, and the checker's. -/
def imageRequestJob (exe : LeanExe) (dir : FilePath) : FetchM (Job (FilePath × FilePath)) :=
  withRegisterJob s!"{exe.name}:verified_extern_imagecheck" do
  let checkerJob ← (← cExe `verified_extern_c_imagecheck).exe.fetch
  let readJob ← (← cExe `verified_extern_c_read).exe.fetch
  let unitsJob ← (← cExe `verified_extern_c_units).exe.fetch
  let shouldExport := exe.supportInterpreter
  let cPkgDir := (← cPackage).dir
  let info ← if shouldExport then exe.root.linkInfoExport.fetch else exe.root.linkInfoNoExport.fetch
  let imps ← (← exe.root.transImports.fetch).await
  let linked := #[exe.root] ++ imps.filter (·.name != exe.root.name)
  let mut nativeJobs := #[]
  for m in linked do
    for f in m.nativeFacets shouldExport do
      nativeJobs := nativeJobs.push <| (← f.fetch m).map (sync := true) (m, f.name, ·)
  -- Every part, at the private level the reader imports at (as the facet passes them).
  let artJobs ← linked.mapM fun m => do
    return (← m.irArts.fetch).map (sync := true) fun a => (m, a)
  let deps := checkerJob.zipWith (·, ·) <| readJob.zipWith (·, ·) <| unitsJob.zipWith (·, ·) <|
    info.zipWith (·, ·) <| (Job.collectArray nativeJobs).zipWith (·, ·) (Job.collectArray artJobs)
  deps.mapM fun (checker, reader, lister, info, natives, irs) => do
    let lean ← getLeanInstall
    if let some (v, x) ← compilerEnvSet? then
      error s!"verified_extern: `{v}` is set (`{x}`); unset it for the image check"
    if let some why ← callerFlagProblem? exe.root then error s!"verified_extern: {why}"
    let pinnedCc := lean.sysroot / "bin" / "clang"
    if lean.customCc || lean.cc != pinnedCc then
      error s!"verified_extern: Lake's C compiler is `{lean.cc}`, not the toolchain's `{pinnedCc}`"
    unless info.libs.isEmpty do
      error s!"verified_extern: `{exe.name}` links the libraries {info.libs.toList.map (·.name)} \
        (extern libraries or precompiled modules), which the image check does not support"
    -- No consumer link argument: a linker script or `--wrap` would change the image in ways the
    -- input trace and the image's symbols do not show (PLAN.md: the profile is the driver's own).
    unless info.args.isEmpty do
      error s!"verified_extern: `{exe.name}` links with the arguments {info.args.toList} \
        (`moreLinkArgs` or `weakLinkArgs` of the executable or its package); the image check links \
        with the toolchain's own arguments and its checked profile only, so remove them"
    if let some why := rootAmbiguity? exe.pkg exe.root.name then error s!"verified_extern: {why}"
    IO.FS.createDirAll (dir / "recompiled")
    IO.FS.createDirAll (dir / "scan")
    -- 2. The link inputs.
    let mut callers : Array (Module × FilePath × Bool) := #[]
    let mut units : Array (Module × FilePath) := #[]
    for o in info.objs do
      let some (m, facet, _) := natives.find? (·.2.2 == o)
        | error s!"verified_extern: the link input `{o}` is not a native object of a module linked \
            into `{exe.name}` (its C object or its `verified_extern.o`, from this build): link \
            inputs from `moreLinkObjs`, other targets or other paths are not supported"
      if facet == `module.verified_extern.o then units := units.push (m, o)
      else if cExportFacets.contains facet then callers := callers.push (m, o, true)
      else if cNoExportFacets.contains facet then callers := callers.push (m, o, false)
      else
        error s!"verified_extern: `{o}` is linked as the native facet `{facet}` of `{m.name}`, \
          which the image check does not support"
    -- 3. The reader and the inventory, on the exact artifacts.
    let setupFile := dir / "scan" / "setup.json"
    let importArts := irs.foldl (init := ({} : Lean.NameMap Lean.ImportArtifacts))
      fun acc (m, a) => acc.insert m.name <| Lean.ImportArtifacts.ofArrays #[
        #[a.olean.path] ++ (a.oleanServer?.map (·.path)).toArray ++
          (a.oleanPrivate?.map (·.path)).toArray,
        (a.irSig?.map (·.path)).toArray ++ (a.ir?.map (·.path)).toArray]
    let setup : Lean.ModuleSetup := { name := exe.root.name, importArts }
    IO.FS.writeFile setupFile (Lean.toJson setup).compress
    let env ← getAugmentedEnv
    -- The digests of every artifact, before anything reads them (the checker checks them again
    -- at the end, and the record holds them).
    let artList := irs.flatMap fun (m, _) =>
      ((importArts.find? m.name).map (·.toArrays.flatten)).getD #[] |>.map (m.name.toString, ·)
    let artShas ← sha256Files (artList.map (·.2.toString))
    let artJson := (artList.zip artShas).map fun ((m, f), h) =>
      Lean.Json.mkObj [("module", m), ("path", f.toString), ("sha256", h)]
    -- Each linked module, elaborated again from its source with the exact artifacts of its
    -- imports: the `.olean` parts, the `.ir` parts and the C file must be those of the build. So
    -- the C file the callers are recompiled from is Lean's output for the very `.olean` the
    -- reader checks, not a file that could have been replaced after Lean wrote it.
    IO.FS.createDirAll (dir / "elab" / "tmp")
    -- Lake's setup of each module comes from its `setup` facet for this build (the setup file
    -- Lake wrote is not restored with artifacts from the cache, and may be stale). A module whose
    -- code generation Lake postpones (`compiler.postponeCompile`, under the module system) is
    -- elaborated without `-c`, and its IR and C file come from `leanir`, as in Lake's `irArts`.
    let tmpEnv := env.push ("TMPDIR", some (dir / "elab" / "tmp").toString)
    let mut elabCmds : Array IO.Process.SpawnArgs := #[]
    let mut elabOuts : Array (Module × FilePath × Option Lean.ModuleSetup) := #[]
    for (m, _) in irs do
      let lakeSetup ← (← m.setup.fetch).await
      let postponed := lakeSetup.isModule &&
        Lean.Compiler.compiler.postponeCompile.get lakeSetup.options.toOptions
      let mi ← (← m.transImports.fetch).await
      let mine := mi.foldl (init := ({} : Lean.NameMap Lean.ImportArtifacts)) fun acc d =>
        match importArts.find? d.name with
        | some a => acc.insert d.name a
        | none => acc
      let mSetup := { lakeSetup with importArts := mine }
      let od := dir / "elab" / m.name.toString
      IO.FS.createDirAll od
      IO.FS.writeFile (od / "setup.json") (Lean.toJson mSetup).compress
      let cArgs := if postponed then #[] else #["-c", (od / "m.c").toString]
      let args := m.weakLeanArgs ++ m.leanArgs ++ #[m.leanFile.toString, "-o",
        (od / "m.olean").toString, "-i", (od / "m.ilean").toString] ++ cArgs ++
        #["--setup", (od / "setup.json").toString]
      elabCmds := elabCmds.push { cmd := lean.lean.toString, env := tmpEnv, args }
      -- `leanir` imports the module itself: from the outputs just written.
      let own := Lean.ImportArtifacts.ofArrays #[#[od / "m.olean", od / "m.olean.server",
        od / "m.olean.private"]]
      let irSetup := if postponed then some { mSetup with importArts := mine.insert m.name own }
        else none
      elabOuts := elabOuts.push (m, od, irSetup)
    let elabRes ← runPool (← parallelism) elabCmds
    let mut irCmds : Array IO.Process.SpawnArgs := #[]
    for (out, (m, od, irSetup?)) in elabRes.zip elabOuts do
      match out with
      | .ok o =>
        unless o.exitCode == 0 do
          error s!"verified_extern: `{m.name}` does not elaborate again with the exact artifacts \
            of its imports:\n{o.stdout}{o.stderr}"
      | .error e => error s!"verified_extern: could not elaborate `{m.name}` again: {e}"
      if let some irSetup := irSetup? then
        IO.FS.writeFile (od / "ir-setup.json") (Lean.toJson irSetup).compress
        let args := #[(od / "ir-setup.json").toString, (od / "m.ir").toString,
          (od / "m.c").toString]
        irCmds := irCmds.push { cmd := lean.leanir.toString, env := tmpEnv, args }
    let irPostponed := elabOuts.filter (·.2.2.isSome)
    for (out, (m, _, _)) in (← runPool (← parallelism) irCmds).zip irPostponed do
      match out with
      | .ok o =>
        unless o.exitCode == 0 do
          error s!"verified_extern: `leanir` fails on `{m.name}`, elaborated again:\n\
            {o.stdout}{o.stderr}"
      | .error e => error s!"verified_extern: could not run `leanir` on `{m.name}`: {e}"
    for ((m, od, _), (_, a)) in elabOuts.zip irs do
      let some c := a.c? | error s!"verified_extern: the build result of `{m.name}` has no C file"
      let pairs : Array (String × Option FilePath × FilePath) := #[
        ("the `.olean`", some a.olean.path, od / "m.olean"),
        ("the `.olean.server`", a.oleanServer?.map (·.path), od / "m.olean.server"),
        ("the `.olean.private`", a.oleanPrivate?.map (·.path), od / "m.olean.private"),
        ("the `.ir.sig`", a.irSig?.map (·.path), od / "m.ir.sig"),
        ("the `.ir`", a.ir?.map (·.path), od / "m.ir"),
        ("the C file", some c.path, od / "m.c")]
      for (what, built?, again) in pairs do
        let present ← again.pathExists
        match built? with
        | none =>
          if present then
            error s!"verified_extern: `{m.name}`, elaborated again, has {what}, which its build \
              result lacks"
        | some built =>
          unless present && (← IO.FS.readBinFile built) == (← IO.FS.readBinFile again) do
            error s!"verified_extern: {what} of `{m.name}` ({built}) is not what Lean writes when \
              it elaborates the module again with the exact artifacts of its imports ({again}): it \
              was changed after Lean wrote it, or built from other inputs; rebuild"
    IO.FS.removeDirAll (dir / "elab" / "tmp")
    let readArgs := #["--setup", setupFile.toString, exe.root.name.toString]
    let readOut ← IO.Process.output { cmd := reader.toString, args := readArgs, env }
    IO.FS.writeFile (dir / "scan" / "read.txt") (readOut.stdout ++ readOut.stderr)
    unless readOut.exitCode == 0 do
      error s!"verified_extern: the C reader rejected the modules of `{exe.name}`:\n\
        {readOut.stdout}{readOut.stderr}"
    let invFile := dir / "scan" / "inventory.json"
    let listArgs := #["--setup", setupFile.toString, "--all", exe.root.name.toString,
      invFile.toString]
    proc { cmd := lister.toString, env := env, args := listArgs }
      (quiet := true)
    let invSha ← sha256File invFile
    let setupSha ← sha256File setupFile
    -- 4. Each caller object against its checked recompilation.
    let mut cmds := #[]
    let mut cFiles : Array (Module × FilePath × FilePath × FilePath × ByteArray ×
      Array (String × FilePath × FilePath × Array String)) := #[]
    for (m, o, isExport) in callers do
      let some (_, ir) := irs.find? (·.1.name == m.name)
        | error s!"verified_extern: no build result for `{m.name}`"
      let some c := ir.c? | error s!"verified_extern: the build result of `{m.name}` has no C file"
      let bytes ← IO.FS.readBinFile c.path
      unless Hash.ofByteArray bytes == c.hash do
        error s!"verified_extern: the C file of `{m.name}` ({c.path}) differs from its build result"
      let ext := ((o.fileName.getD "").splitOn ".").drop 1 |> ".".intercalate
      let re := dir / "recompiled" / s!"{m.name}.{ext}"
      -- `Lake.Internal.buildLeanO`: the toolchain's include directory and C flags, the (checked,
      -- empty) `weakLeancArgs`, and the module's `leancArgs`.
      let traceArgs := m.leancArgs ++ (if isExport then #["-DLEAN_EXPORTING"] else #[])
      let compile (src out : FilePath) := #["-c", "-o", out.toString, src.toString, "-I",
        lean.includeDir.toString] ++ lean.ccFlags ++ m.weakLeancArgs ++ traceArgs
      cmds := cmds.push
        ({ cmd := lean.cc.toString, args := compile c.path re } : IO.Process.SpawnArgs)
      let names := #[(m.cFile.fileName.getD ""), (artifactPath c.hash "c").toString].filter
        (· != (c.path.fileName.getD ""))
      let alts := names.toList.eraseDups.toArray.map fun (name : String) =>
        let altDir := dir / "recompiled" / "as" / m.name.toString / name
        (name, altDir / name, altDir / s!"{name}.{ext}",
          compile (altDir / name) (altDir / s!"{name}.{ext}"))
      cFiles := cFiles.push (m, o, c.path, re, bytes, alts)
    let run (cmds : Array IO.Process.SpawnArgs) : JobM (Array IO.Process.Output) := do
      (← runPool (← parallelism) cmds).mapM fun
        | .ok out => pure out
        | .error e => error s!"verified_extern: could not run the C compiler: {e}"
    let outs ← run cmds
    let mut callerJson := #[]
    let mut retry := #[]
    for ((m, o, cFile, re, bytes, alts), out) in cFiles.zip outs do
      unless out.exitCode == 0 do
        error s!"verified_extern: the checked recompilation of {cFile} failed:\n{out.stderr}"
      if (← IO.FS.readBinFile o) == (← IO.FS.readBinFile re) then
        callerJson := callerJson.push <| Lean.Json.mkObj [("module", m.name.toString),
          ("object", o.toString), ("recompiled", re.toString),
          ("recompiledSha256", ← sha256File re), ("c", cFile.toString)]
      else
        for (_, src, _, _) in alts do
          IO.FS.createDirAll (src.parent.getD dir)
          IO.FS.writeBinFile src bytes
        retry := retry.push (m, o, cFile, re, alts)
    let altOuts ← run <| retry.flatMap fun (_, _, _, _, alts) =>
      alts.map fun (_, _, _, args) => ({ cmd := lean.cc.toString, args } : IO.Process.SpawnArgs)
    let mut rest := altOuts.toList
    for (m, o, cFile, re, alts) in retry do
      let obj ← IO.FS.readBinFile o
      let mut matched := none
      for (_, _, alt, _) in alts do
        let out :: more := rest | error "verified_extern: a recompilation was not run"
        rest := more
        unless out.exitCode == 0 do
          error s!"verified_extern: the checked recompilation of {cFile} (as {alt}) failed:\n\
            {out.stderr}"
        if matched.isNone && obj == (← IO.FS.readBinFile alt) then matched := some alt
      let some alt := matched
        | error s!"verified_extern: the caller object `{o}` of `{m.name}` does not match its \
            checked recompilation (from `{cFile}` and copies of it under the names \
            {alts.toList.map (·.1)}; the recompiled object is {re}): it was built with other \
            options, or restored from elsewhere. Remove it and run `lake build` again"
      callerJson := callerJson.push <| Lean.Json.mkObj [("module", m.name.toString),
        ("object", o.toString), ("recompiled", alt.toString),
        ("recompiledSha256", ← sha256File alt), ("c", cFile.toString)]
    -- 5. The request: the parts of Lake's link command for the executable (`buildLeanExeSync`),
    -- with no consumer argument (refused above).
    let req := Lean.Json.mkObj [("schema", "verified_extern.c.imagecheck-request-1"),
      ("target", Lean.Json.mkObj [("package", exe.pkg.baseName.toString),
        ("name", exe.name.toString)]),
      ("name", exe.file.fileName.getD exe.name.toString), ("dir", dir.toString),
      ("toolchain", toolchainJson lean), ("cc", lean.cc.toString),
      ("sysroot", lean.sysroot.toString),
      ("objects", Lean.toJson (info.objs.map (·.toString))),
      ("exeOnlyLinkArgs", Lean.toJson exe.exeOnlyLinkArgs),
      ("sharedLean", Lean.toJson exe.sharedLean),
      ("artifacts", Lean.Json.arr artJson),
      ("inventorySha256", invSha), ("setupSha256", setupSha),
      ("callers", Lean.Json.arr callerJson),
      ("units", Lean.Json.arr <| units.map fun (m, o) => Lean.Json.mkObj [
        ("module", m.name.toString), ("object", o.toString),
        ("record", ((o.parent.getD ".") / "unit.json").toString)]),
      ("inventory", invFile.toString), ("setup", setupFile.toString)]
    -- The pinned `lean-cc`, if it is installed, for the `lvcc` units (the checker requires it to
    -- be the one each such unit's facet recorded).
    let req := match ← pinnedLeanCc? cPkgDir with
      | .ok l => req.setObjVal! "leanCc" (Lean.Json.mkObj [("path", l.path.toString),
          ("sha256", l.sha256), ("rev", l.rev)])
      | .error _ => req
    let reqFile := dir / "request.json"
    IO.FS.writeFile reqFile (req.pretty ++ "\n")
    return (reqFile, checker)

/-- Image-check the given executables. -/
script verified_extern_imagecheck (args) do
  let ws ← getWorkspace
  if args.isEmpty then
    IO.eprintln "usage: lake run verified_extern_imagecheck EXE…"
    return 2
  let mut failed := #[]
  for a in args do
    match resolveExe ws a with
    | .error e => IO.eprintln s!"verified_extern_imagecheck: {e}"; failed := failed.push a
    | .ok exe =>
      -- An earlier check's outputs are removed first: a check that fails at any step leaves no
      -- image and no record.
      let dir := imageDir ws exe
      if ← dir.pathExists then IO.FS.removeDirAll dir
      try
        let (req, checker) ← runBuild (imageRequestJob exe dir)
        let out ← IO.Process.output { cmd := checker.toString, args := #[req.toString] }
        IO.print out.stdout
        IO.eprint out.stderr
        unless out.exitCode == 0 do throw <| IO.userError "the link audit failed (above)"
        IO.println s!"verified_extern_imagecheck: `{a}` is image-checked; the checked image and \
          its record are in {dir}"
      catch e =>
        IO.eprintln s!"verified_extern_imagecheck: `{a}` is not image-checked: {e}"
        failed := failed.push a
  return if failed.isEmpty then 0 else 1

/-! ## The replay

`lake run verified_extern_replay --image EXE…`, after `lake run verified_extern_imagecheck EXE`:
1. copies the image record `image.json`, its inventory and its setup file once into its own
   directory, reads only those copies, and requires an image-checked record of `EXE`, made with this
   workspace's toolchain;
2. requires the checked image, the copies and every artifact to have the SHA-256 the record lists,
   and the record's artifacts to be exactly those the setup names (the `.olean` and `.ir` parts the
   reader read), so that a rebuild, or a change to the image after the check, cannot be marked
   replay-checked;
3. runs `verified_extern_c_replay` on every module with C bindings in the inventory (the record's
   summary must name the same modules), each in a fresh process
   (`VerifiedExternCTools/Replay.lean`), on the copies, and so on exactly those artifacts;
4. checks all of this again, requires the record to be the same one, and writes `replay.json`
   beside it, from the copy it read first, with the digests of the image, the image record and
   each module's replay record, and the status `replay-checked`.

`--image EXE --record FILE` replays the image record `FILE` instead of the image check's own, for a
copy of the image check's directory (the image's path in the record is relative to it). -/

/-- The image record of `exe` at `recFile`, checked: the record, the inventory and the setup file
are copied once into `snap` (the replay's own directory), and those copies are what is read and
what the workers are given; the image, the copies and every artifact must have the digests the
record lists, and the record's artifacts must be exactly the setup's. Returns the copied setup and
inventory, the modules with bindings (from the inventory, which the record's summary must match),
the record and its SHA-256. -/
def checkImageRecord (ws : Workspace) (exe : LeanExe) (recFile snap : FilePath) :
    IO (FilePath × FilePath × Array String × Lean.Json × String) := do
  let fail {α} (m : String) : IO α :=
    throw <| IO.userError s!"verified_extern_replay: `{exe.name}`: {m}"
  let dir := recFile.parent.getD "."
  unless ← recFile.pathExists do
    fail s!"no image record {recFile}; run `lake run verified_extern_imagecheck {exe.name}` first"
  IO.FS.createDirAll snap
  let copy (f : FilePath) (name : String) : IO (FilePath × String) := do
    let c := snap / name
    IO.FS.writeBinFile c (← IO.FS.readBinFile f)
    return (c, ← sha256File c)
  let parse (f : FilePath) : IO Lean.Json := do
    match Lean.Json.parse (← IO.FS.readFile f) with
    | .ok j => pure j
    | .error e => fail s!"{f} is not JSON: {e}"
  let (recCopy, recSha) ← copy recFile "image.json"
  let rec_ ← parse recCopy
  let r : Except String _ := do
    unless (← rec_.getObjValAs? String "schema") == "verified_extern.c.image-1" &&
        (← rec_.getObjValAs? String "status") == "image-checked" do
      throw "not an image-checked record"
    let t ← rec_.getObjVal? "target"
    unless (← t.getObjValAs? String "package") == exe.pkg.baseName.toString &&
        (← t.getObjValAs? String "name") == exe.name.toString do
      throw s!"it is the record of another target ({t.compress})"
    unless (← rec_.getObjVal? "toolchain") == toolchainJson ws.lakeEnv.lean do
      throw "it was checked with another toolchain than this workspace's"
    let file (k : String) : Except String (String × String) := do
      let o ← rec_.getObjVal? k
      return (← o.getObjValAs? String "path", ← o.getObjValAs? String "sha256")
    let arts ← (← (← rec_.getObjVal? "artifacts").getArr?).mapM fun a => do
      return ((← a.getObjValAs? String "path" : String),
        (← a.getObjValAs? String "sha256" : String))
    let mods ← (← (← rec_.getObjVal? "bindings").getArr?).mapM (·.getObjValAs? String "module")
    return ((← rec_.getObjValAs? String "image" : String),
      (← rec_.getObjValAs? String "sha256" : String),
      ← file "inventory", ← file "setup", arts, mods)
  let (image, imageSha, (inv, invSha), (setup, setupSha), arts, summary) ← match r with
    | .ok x => pure x
    | .error e => fail s!"the image record {recFile}: {e}"
  let check (what path sha : String) : IO Unit := do
    unless ← FilePath.pathExists path do fail s!"{what} {path} no longer exists"
    unless (← sha256File path) == sha do
      fail s!"{what} {path} no longer has the SHA-256 its image record lists; run the image check \
        again"
  check "the checked image" (dir / image).toString imageSha
  let (invCopy, invSha') ← copy inv "inventory.json"
  let (setupCopy, setupSha') ← copy setup "setup.json"
  unless invSha' == invSha do
    fail s!"the inventory {inv} no longer has the SHA-256 its image record lists"
  unless setupSha' == setupSha do
    fail s!"the setup file {setup} no longer has the SHA-256 its image record lists"
  -- The record's artifacts are exactly the setup's, and each still has its digest.
  let setupJ ← parse setupCopy
  let some (.obj importArts) := (setupJ.getObjVal? "importArts").toOption
    | fail s!"the setup file {setup} has no `importArts`"
  let mut setupFiles : Array String := #[]
  for ⟨_, v⟩ in importArts.toArray do
    let some (arrs : Array (Array String)) := (Lean.fromJson? v).toOption
      | fail s!"the setup file {setup} is malformed"
    setupFiles := setupFiles ++ arrs.flatten
  unless setupFiles.qsort (· < ·) == (arts.map (·.1)).qsort (· < ·) do
    fail "the record's artifacts are not exactly those of its setup file"
  let hs ← sha256Files (arts.map (·.1))
  for ((p, h), h') in arts.zip hs do
    unless h == h' do
      fail s!"the artifact {p} no longer has the SHA-256 its image record lists; run the image \
        check again"
  -- The worklist: every module with a binding in the inventory, which the summary must match.
  let invJ ← parse invCopy
  let some recs := (invJ.getArr?).toOption | fail s!"the inventory {inv} is malformed"
  let some all := recs.mapM (fun r => (r.getObjValAs? String "module").toOption)
    | fail s!"the inventory {inv} has a binding without a module"
  let mods := all.toList.eraseDups.toArray.qsort (· < ·)
  unless mods == (summary.toList.eraseDups.toArray.qsort (· < ·)) do
    fail s!"the record's bindings name the modules {summary.toList.eraseDups}, but its inventory \
      has bindings in {mods.toList}"
  return (setupCopy, invCopy, mods, rec_, recSha)

/-- Replay the image-checked images of the given executables. -/
script verified_extern_replay (args) do
  let ws ← getWorkspace
  -- `--record FILE`: the image record at `FILE` (a copy of the image check's directory), not the
  -- image check's own; for one executable.
  let (exes, record?) := match args with
    | ["--image", exe, "--record", f] => ([exe], some (FilePath.mk f))
    | "--image" :: rest => (rest, none)
    | _ => ([], none)
  if exes.isEmpty || exes.any (·.startsWith "-") then
    IO.eprintln "usage: lake run verified_extern_replay --image EXE… | --image EXE --record FILE"
    return 2
  let some cpkg := ws.findPackageByName? `verified_extern_c
    | IO.eprintln "verified_extern_replay: no package `verified_extern_c`"; return 1
  let some replayExe := cpkg.findLeanExe? `verified_extern_c_replay
    | IO.eprintln "verified_extern_replay: no executable `verified_extern_c_replay`"; return 1
  let mut failed := #[]
  for a in exes do
    try
      let exe ← IO.ofExcept ((resolveExe ws a).mapError IO.userError)
      let recFile := record?.getD (imageDir ws exe / "image.json")
      let dir := recFile.parent.getD "."
      if ← (dir / "replay.json").pathExists then IO.FS.removeFile (dir / "replay.json")
      if ← (dir / "replay").pathExists then IO.FS.removeDirAll (dir / "replay")
      let snap := dir / "replay" / "snapshot"
      let (setup, inv, mods, rec_, recSha) ← checkImageRecord ws exe recFile snap
      let tool ← runBuild (cfg := { verbosity := .quiet }) replayExe.exe.fetch
      let env ← getAugmentedEnv
      let cmds := mods.map fun m => ({ cmd := tool.toString, env := env, args := #["--setup",
        setup.toString, "--inventory", inv.toString, "--record",
        (dir / "replay" / s!"{m}.json").toString, m] } : IO.Process.SpawnArgs)
      let mut bad := #[]
      for (m, out) in mods.zip (← runPool (← parallelism) cmds) do
        match out with
        | .ok out =>
          IO.print out.stdout
          IO.eprint out.stderr
          unless out.exitCode == 0 do bad := bad.push m
        | .error e => IO.eprintln s!"verified_extern_replay: {m}: {e}"; bad := bad.push m
      unless bad.isEmpty do throw <| IO.userError s!"the replay of {bad.toList} failed (above)"
      -- Nothing changed while it was replayed: the same record, image and artifacts.
      let (_, _, _, _, recSha') ← checkImageRecord ws exe recFile (dir / "replay" / "after")
      unless recSha' == recSha do
        throw <| IO.userError s!"the image record {recFile} changed during the replay"
      IO.FS.removeDirAll (dir / "replay" / "after")
      let mut records := #[]
      for m in mods do
        let f := dir / "replay" / s!"{m}.json"
        records := records.push <| Lean.Json.mkObj [("module", m), ("record", f.toString),
          ("sha256", ← sha256File f)]
      let j := Lean.Json.mkObj [("schema", "verified_extern.c.image-replay-1"),
        ("target", (rec_.getObjVal? "target").toOption.getD .null),
        ("image", (rec_.getObjVal? "image").toOption.getD .null),
        ("sha256", (rec_.getObjVal? "sha256").toOption.getD .null),
        ("imageRecord", Lean.Json.mkObj [("path", recFile.toString),
          ("sha256", recSha)]),
        ("modules", Lean.Json.arr records), ("status", "replay-checked")]
      IO.FS.writeFile (dir / "replay.json") (j.pretty ++ "\n")
      IO.println s!"verified_extern_replay: `{a}` is replay-checked: {mods.size} module(s) with C \
        bindings replayed by the kernel, with the image's artifacts; the record is \
        {dir / "replay.json"}"
    catch e =>
      IO.eprintln s!"verified_extern_replay: `{a}` is not replay-checked: {e}"
      failed := failed.push a
  return if failed.isEmpty then 0 else 1

/-! ## Examples

Milestone 1's exit, SipHash-1-3 and FNV-1a on a word; and xorshift64 (`Examples.Xorshift`, imported
by neither of the first two executables, and called by none); and two inline units: doubling
(`Examples.Double`) and tripling
(`Examples.InlineInclude`, whose quoted include resolves next to its module). Milestone 1b's `lvcc`
units, compiled by `lean-cc`: phase 0's function (`Examples.Mix`, a file with a quoted include) and
a rotation (`Examples.Rotl`, inline, with a `static` helper), in the library `ExamplesLvcc`;
`c_examples_difftest` links them with the clang units above, in one image. They are not in
`Examples`, whose archive (`Examples:static`, which runs every clang example's facet) may not take
an `lvcc` unit (*Dynamic exports*). -/

/-- The replay of the expected records of the manifests `manifests` (relative to the package `pkg`),
lean-c-frontend's lakefile pattern (docs/INTERFACE.md upstream, *Rebuilds*): its trace is the line
the pinned `lean-cfront-embed check` prints (`frontendEmbedExe`), a SHA-256 over the manifests,
their locators, their expected records (`include_c`'s and `inline_c`'s), every lookup, misses
included, the raw bytes of every recorded file and every query. A library lists it in its
`extraDepTargets`, so that a change to any of them re-elaborates its modules, which then report the
drift (or freeze the new record, after `lake exe lean-cfront-embed update`). It runs in the
build's working directory, with the manifests' paths in the package, as the elaboration and the
units check do, and with Lake's toolchain for the toolchain roots. -/
def cRecords (pkg : Package) (manifests : Array FilePath) : FetchM (Job Unit) := do
  let job ← frontendEmbedJob
  let sysroot ← getLeanSysroot
  job.mapM fun path => do
    -- The manifests by their paths in the package, from the build's working directory (no `cwd`),
    -- which is also the elaboration's (Lake runs `lean` there) and the units check's: so a relative
    -- directory in a manifest's `M.local.json`, which lean-c-frontend reads against the working
    -- directory, binds the same directory for all three, also when `pkg` is a dependency.
    let args := #["check", "--sysroot", sysroot.toString] ++ manifests.map (pkg.dir / · |>.toString)
    let out ← captureProc { cmd := path.toString, args }
    setTrace (.ofHash (pureHash out) "cfrontend records")

/-- The examples' records: a change to a C file, or a header, re-elaborates the modules that
include them. -/
target example_records pkg : Unit := cRecords pkg #["examples/Examples/c.json"]

/-- `lake script run verified_extern_object_audit <unit.json> <object>`: the facet's symbol audit
(`objectProblem?`) of `object`, for the unit whose facet record is `unit.json` (its verified
symbols, and for `lvcc` the text anchor of its AST record's unit tag). scripts/c-backend.sh runs it
on edited copies of an `lvcc` object, for the bounds of the text-anchor exception. -/
script verified_extern_object_audit (args) do
  let [u, o] := args
    | IO.eprintln "usage: lake script run verified_extern_object_audit <unit.json> <object>"
      return 2
  let j ← IO.ofExcept <| Lean.Json.parse (← IO.FS.readFile u)
  let syms ← IO.ofExcept <| j.getObjValAs? (Array String) "symbols"
  let mod := (j.getObjValAs? String "module").toOption.getD "?"
  let anchor? ← match (j.getObjVal? "lvcc").toOption with
    | none => pure none
    | some l => do
      let r ← IO.ofExcept <| Lean.Json.parse
        (← IO.FS.readFile (← IO.ofExcept <| l.getObjValAs? String "record"))
      let tag ← IO.ofExcept <| ((r.getObjVal? "config").bind (·.getObjVal? "unitTag")).bind
        (·.getObjValAs? String "tag")
      pure (some (lvccTextAnchor tag))
  match ← objectProblem? mod.toName o syms anchor? with
  | some p => IO.eprintln p; return 1
  | none => IO.println "verified_extern_object_audit: ok"; return 0

lean_lib Examples where
  srcDir := "examples"
  roots := #[`Examples.Double, `Examples.Fnv1a, `Examples.InlineInclude, `Examples.SipHash,
    `Examples.Xorshift]
  extraDepTargets := #[`example_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- The `lvcc` examples (milestone 1b). -/
lean_lib ExamplesLvcc where
  srcDir := "examples"
  roots := #[`Examples.Mix, `Examples.Rotl]
  extraDepTargets := #[`example_records]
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

/-- An executable that imports `Examples.Xorshift` without calling it (scripts/c-image.sh: its
verified section survives the image check's link). -/
lean_exe c_examples_unreferenced where
  srcDir := "examples"
  root := `ExamplesUnreferenced

/-- A root whose code generation Lake postpones to `leanir` (`ExamplesPostponed`). -/
lean_exe c_examples_postponed where
  srcDir := "examples"
  root := `ExamplesPostponed
  leanOptions := #[⟨`compiler.postponeCompile, true⟩]

/-! ## Must-fail fixtures (scripts/c-backend.sh)

Each module of `CRejectFacet` is accepted by the attribute but must fail its `verified_extern.o`
facet. Not part of any default target. The attribute's must-fail fixtures (`Reject.NotLiteral`,
`Reject.InlineNotLiteral`, `Reject.CrossModule`, `Reject.NotScalar`) are elaborated by the script
alone; `Reject.InlineSource` is the inline unit `Reject.InlineNotLiteral` names, with no binding.
`Reject.Dialect`'s manifest gives a dialect other than `gnu17`; `Reject.Debug`'s defines no
`NDEBUG`; `Reject.PredefModule`'s gives a predefined-macro set that clang's differs from.
`Reject.SysWarning` and `Reject.SysSplice` include headers of a system root (`sys.json`'s `vxsys`):
a `#warning` that only the frontend reports, a `#line` split by a backslash, a space and a
newline, which clang splices, and a query clang answers otherwise that changes only the files read
(`Reject.SysQueryRead`), a NUL byte before a `#line` (`Reject.SysNul`), and a `#line` after a header name with an
apostrophe (`Reject.SysApostrophe`); `Reject.SysHeaderPragma` makes a user root's header
(`sysuser.json`'s `vxuser`) a system header through a system header's macro. `Reject.SysNonAscii`
has a non-ASCII character in a system root's header outside a comment (one in a comment is
admitted), and `Reject.SysImpersonate` gives an assembler label's line to the toolchain's
`<stdint.h>` by a pair of GNU line markers in a system root's header. `Reject.WideEnum` has an elaboration warning of the frontend's. -/

target reject_records pkg : Unit :=
  cRecords pkg #["tests/Reject/c.json", "tests/Reject/c17.json", "tests/Reject/debug.json",
    "tests/Reject/alias.json", "tests/Reject/qalias.json", "tests/Reject/nobf.json",
    "tests/Reject/predef.json", "tests/Reject/undef.json", "tests/Reject/sys.json",
    "tests/Reject/sysuser.json"]

lean_lib CRejectFacet where
  srcDir := "tests"
  roots := #[`Reject.WrongType, `Reject.ExtraGlobal, `Reject.Undefined, `Reject.SecondName,
    `Reject.Data, `Reject.CallsVerified, `Reject.Whitespace, `Reject.Dialect, `Reject.Debug, `Reject.Payload,
    `Reject.HasIncludeDots, `Reject.HasAttribute, `Reject.AliasRoot,
    `Reject.QueryAlias, `Reject.Fenv, `Reject.PragmaOp, `Reject.ConstantP, `Reject.Ucn,
    `Reject.NoBitFieldProfile, `Reject.WideBitField, `Reject.ExpectHint, `Reject.PragmaOnce,
    `Reject.PredefModule, `Reject.ExplicitUndef, `Reject.InlineSource,
    `Reject.SetAlias, `Reject.AsmLabel, `Reject.LineMarker,
    `Reject.DigraphLine, `Reject.Warning, `Reject.SplitDigraph,
    `Reject.Time, `Reject.Override, `Reject.OtherExtern, `Reject.GnuAsm, `Reject.SysWarning,
    `Reject.SysSplice, `Reject.SysQueryRead, `Reject.WideEnum,
    `Reject.SysNul, `Reject.SysApostrophe, `Reject.SysHeaderPragma, `Reject.SysNonAscii,
    `Reject.SysImpersonate]
  extraDepTargets := #[`reject_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- The records' must-fail fixtures (scripts/c-backend.sh): each module of `CRejectRecords` builds,
and must then fail its `verified_extern.o` facet once the script, in a disposable copy of the
checkout, edits its C file (`Drift.Edit`), removes its manifest (`Drift.Missing`), replaces its
manifest by a symbolic link (`Drift.Symlink`), or patches the copy's checkout of lean-c-frontend
so that `lean-cfront-embed headers` writes a frontend header it reads with other bytes
(`Drift.Header`, refused as a checkout whose files are not the pinned commit's). The library deliberately has no
`cRecords` target in its `extraDepTargets`, so that the change does not re-elaborate the modules
(where `include_c` would report it) and reaches the facet's own checks. Each module has a manifest
of its own, so that each change concerns one module only. -/
lean_lib CRejectRecords where
  srcDir := "tests"
  roots := #[`Drift.Edit, `Drift.Missing, `Drift.Symlink, `Drift.Header]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-! The `lvcc` compiler's must-fail fixtures (milestone 1b): each module of `CRejectLvcc` is
accepted by the attribute but must fail its `verified_extern.o` facet: a unit outside `lean-cc`'s
slices (`RejectLvcc.ThreadLocal`), one
unit whose bindings select two compilers (`RejectLvcc.Mixed`), a snapshot that names an
identifier lean-cc could predefine (`RejectLvcc.Reserved`, and `RejectLvcc.UndefLinux`, which
undefines clang's `linux`), one that calls a builtin the two
compilers evaluate differently (`RejectLvcc.ConstantP`, which the check of both texts refuses
first, as for a `clang` unit), one that calls a builtin clang and lean-c-frontend evaluate alike
but lean-cc does not (`RejectLvcc.Expect`), one that defines a function named as an
allowed builtin (`RejectLvcc.BuiltinDecl`, and the same unit bound at the `clang` level,
`RejectLvcc.ClangBuiltinDecl`, with `RejectLvcc.ClangBuiltinLabel` for a label), and one that only the clang gate refuses (an unused
local, `RejectLvcc.UnusedLocal`). The script builds each module's facet, not the library's archive
(which refuses an `lvcc` unit). A wrong pin (`CLvccPin`, below) and the text-anchor audit are
scripts/c-backend.sh's, and a tampered record and a record that does not match its object are
scripts/c-image.sh's (the checker on a scratch request). -/

target reject_lvcc_records pkg : Unit := cRecords pkg #["tests/RejectLvcc/c.json"]

lean_lib CRejectLvcc where
  srcDir := "tests"
  roots := #[`RejectLvcc.ThreadLocal, `RejectLvcc.Mixed,
    `RejectLvcc.Reserved, `RejectLvcc.ConstantP, `RejectLvcc.BuiltinDecl, `RejectLvcc.UnusedLocal,
    `RejectLvcc.BuiltinLabel, `RejectLvcc.UndefLinux, `RejectLvcc.Expect,
    `RejectLvcc.ClangBuiltinDecl, `RejectLvcc.ClangBuiltinLabel]
  extraDepTargets := #[`reject_lvcc_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-! ## Must-build fixtures (scripts/c-backend.sh)

Each module of `CAcceptFacet` must pass its `verified_extern.o` facet: an attribute argument named
`alias` (`Accept.AttrArgs`), an inline unit that includes a sibling named `unit.c`
(`Accept.SiblingUnit`), and `__FILE__` and `__BASE_FILE__` under the unit's own name
(`Accept.FileName`, and `Accept.SiblingUnit` for an inline unit), and a unit whose manifest
defines macros with several parameters (`Accept.MacroParams`), and bindings stated with
`LeanCImplementsFrom Inv`, an applied and a constant `Inv` (`Accept.ImplFrom`,
`Accept.ImplFromConst`), and a declaration whose type spells `UInt64` through aliases
(`Accept.Alias`). `CAcceptMachine` holds a unit whose
manifest has a machine root (`Accept.MachineRoot`, bound by `machine.local.json`, which
scripts/c-backend.sh writes). Each module of `CAcceptLvcc`
must pass it too (the script builds each module's facet, not the library's archive): an `lvcc`
unit whose conditionals clang and lean-cc's own preprocessing would decide differently
(`Accept.LvccView`), and an `lvcc` unit whose file name begins with `@`, calling two of the
builtins an `lvcc` unit may call (`Accept.LvccAt`), and `lvcc` units in files whose names are 249
and 250 bytes long (the longest a unit can have: its expected record's name is 5 bytes longer),
which the facet stages under a bounded name (`Accept.LvccLong249`,
`Accept.LvccLong250`). -/

target accept_records pkg : Unit :=
  cRecords pkg #["tests/Accept/c.json", "tests/Accept/prefix.json", "tests/Accept/nostdint.json",
    "tests/Accept/params.json"]

lean_lib CAcceptFacet where
  srcDir := "tests"
  roots := #[`Accept.AttrArgs, `Accept.SiblingUnit, `Accept.FileName, `Accept.DeclsApart, `Accept.Predefined, `Accept.InlineSelf,
    `Accept.PrefixSep, `Accept.NoStdint, `Accept.ImplChoices, `Accept.Expect,
    `Accept.MacroParams, `Accept.ImplFrom, `Accept.ImplFromConst, `Accept.Alias]
  extraDepTargets := #[`accept_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- The records of `CGlibc`, units of lean-ffi-proofs' header profile, whose machine root is this
host's C library headers: not checked in, but written by `lake exe lean-cfront-embed update` in
scripts/c-backend.sh's scratch copy, which binds the root (`tests/Glibc/lean.local.json`). -/
target glibc_records pkg : Unit := cRecords pkg #["tests/Glibc/lean.json"]

/-- The units that include `lean.h` (scripts/c-backend.sh, each module's facet): under
lean-ffi-proofs' header profile (no elementwise builtins, the minimal `<math.h>`), `lean.h`
includes the frontend's `<math.h>`, and through it the C library's, under the machine root
`vx_usr`. Must build: `Glibc.Fnv1a` (lean-ffi-proofs' FNV-1a, as their fixture writes it) and
`Glibc.LeanHeader` (`lean.h`'s file-scope `;` at the pinned GNU dialect); must fail:
`Glibc.LvccLeanHeader` (an `lvcc` unit that includes `lean.h`). In a library of their own: they
need a binding of the C library's headers and records written on this host. -/
lean_lib CGlibc where
  srcDir := "tests"
  roots := #[`Glibc.Fnv1a, `Glibc.LeanHeader, `Glibc.LvccLeanHeader]
  extraDepTargets := #[`glibc_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- The records of `Accept.MachineRoot`, apart: its manifest's machine root needs a local binding
(`tests/Accept/machine.local.json`, which scripts/c-backend.sh writes), which no other fixture
needs. -/
target machine_records pkg : Unit := cRecords pkg #["tests/Accept/machine.json"]

/-- `Accept.MachineRoot`, a unit whose manifest has a machine root, in a library of its own, so that
the other fixtures build without its binding. -/
lean_lib CAcceptMachine where
  srcDir := "tests"
  roots := #[`Accept.MachineRoot]
  extraDepTargets := #[`machine_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

lean_lib CAcceptLvcc where
  srcDir := "tests"
  roots := #[`Accept.LvccView, `Accept.LvccAt, `Accept.LvccLong249, `Accept.LvccLong250]
  extraDepTargets := #[`accept_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

target pin_records pkg : Unit := cRecords pkg #["tests/Pin/c.json"]

/-- The wrong-pin fixtures (scripts/c-backend.sh): `Pin.Lvcc`, an `lvcc` unit, compiled by the
`lean-cc` under `c/.lake/lean-cc-fixture` (`lvccPinFixtureLib`), where the script installs scratch
copies of the pinned one (a copy, then copies whose `pin.json` gives another digest or another
commit), in a disposable copy of the checkout, never touching the live installation. -/
lean_lib CLvccPin where
  srcDir := "tests"
  roots := #[`Pin.Lvcc]
  extraDepTargets := #[`pin_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

target stable_records pkg : Unit := cRecords pkg #["tests/Stable/c.json"]

/-- The identical-bytes regression (scripts/c-backend.sh): `Stable.Comment`, a clang unit that the
script edits in a comment only, in a disposable copy of the checkout, so that two builds give the
same object bytes with two records, each published under its own key. -/
lean_lib CStableRecord where
  srcDir := "tests"
  roots := #[`Stable.Comment]
  extraDepTargets := #[`stable_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- MUST FAIL the replay (scripts/c-image.sh): a spec proved from a theorem the kernel never
checked (`SkipKernel.Lemma`, under `debug.skipKernelTC`). Everything before the replay accepts
it. -/
target skip_kernel_records pkg : Unit := cRecords pkg #["tests/SkipKernel/c.json"]

lean_lib CSkipKernel where
  srcDir := "tests"
  roots := #[`SkipKernel.Lemma, `SkipKernel.Binding]
  extraDepTargets := #[`skip_kernel_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- MUST FAIL the replay (scripts/c-image.sh): see `CSkipKernel`. -/
lean_exe c_skip_kernel where
  srcDir := "tests"
  root := `SkipKernel.Main

/-- MUST FAIL the image check (scripts/c-image.sh): a consumer link argument, here one that wraps
a verified symbol. -/
lean_exe c_reject_link_args where
  srcDir := "tests"
  root := `Flags.LinkArgs
  moreLinkArgs := #["-Wl,--wrap=vx_fnv1a_word"]

/-- MUST FAIL the link (scripts/c-backend.sh): an executable with `supportInterpreter` (Lake links it
with `-rdynamic`) that links an `lvcc` binding, whose symbol lean-cc cannot hide. -/
lean_exe c_reject_lvcc_interp where
  srcDir := "tests"
  root := `Flags.LvccInterp
  supportInterpreter := true

/-- MUST FAIL the link (scripts/c-backend.sh): an executable without `supportInterpreter` whose own
link arguments export its symbols, linking an `lvcc` binding. -/
lean_exe c_reject_lvcc_rdynamic where
  srcDir := "tests"
  root := `Flags.LvccRdynamic
  moreLinkArgs := #["-rdynamic"]

/-- MUST FAIL the link (scripts/c-backend.sh): an executable whose own link arguments name a clang
configuration file, whose options (it could hold `-rdynamic`) clang reads after the check. -/
lean_exe c_reject_lvcc_config where
  srcDir := "tests"
  root := `Flags.LvccConfig
  moreLinkArgs := #["--config=vx-lvcc-export.cfg"]

/-- A shared library for `c_reject_lvcc_link_libs` to link: the clang fixture `CStableRecord`'s. -/
target vx_lvcc_link_lib : Dynlib := do
  let some lib ← findLeanLib? `CStableRecord | error "verified_extern: no library `CStableRecord`"
  lib.shared.fetch

/-- MUST FAIL the link (scripts/c-backend.sh): an executable without exported link arguments that
links a shared library (`moreLinkLibs`), to which the linker exports the definitions it refers to,
linking an `lvcc` binding. -/
lean_exe c_reject_lvcc_link_libs where
  srcDir := "tests"
  root := `Flags.LvccLinkLibs
  moreLinkLibs := #[vx_lvcc_link_lib]

/-- MUST FAIL (scripts/c-backend.sh): a custom target that fetches an `lvcc` unit object itself,
which the fetch guard refuses by default, as it is not Lake's own link of an executable. -/
target c_reject_lvcc_fetch : FilePath := do
  let some m ← findModule? `Examples.Mix | error "verified_extern: no module `Examples.Mix`"
  (m.facet `verified_extern.o).fetch

target shared_lvcc_records pkg : Unit := cRecords pkg #["tests/Shared/c.json"]

/-- MUST FAIL as an archive or a shared library (scripts/c-backend.sh): `CRejectLvccShared:static`,
`:static.export` and `:shared`, and `Shared.LvccLib:dynlib`, may not take an `lvcc` unit; the
module's own facet builds. -/
lean_lib CRejectLvccShared where
  srcDir := "tests"
  roots := #[`Shared.LvccLib]
  extraDepTargets := #[`shared_lvcc_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- The records of `Ambiguous.Root`. -/
target ambiguous_records pkg : Unit := cRecords pkg #["tests/Ambiguous/c.json"]

/-- The library of `Ambiguous.Root`, the root of `c_ambiguous_root`. -/
lean_lib CAmbiguousRoot where
  srcDir := "tests"
  roots := #[`Ambiguous.Root]
  extraDepTargets := #[`ambiguous_records]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

/-- MUST FAIL (scripts/c-image.sh): an executable whose root is also a module of a library
(`Ambiguous.Root`, of `CAmbiguousRoot`), so Lake links the module once for both targets. A module
of its own (not one of the examples): a direct `lake build` of a module takes an executable's root
first, whose trace has the executable's `extraDepTargets`, not the library's; this one has the
records too. -/
lean_exe c_ambiguous_root where
  srcDir := "tests"
  root := `Ambiguous.Root
  extraDepTargets := #[`ambiguous_records]

/-- MUST FAIL (scripts/c-image.sh): a library with a C binding whose native facets omit
`verified_extern.o` (Lake's default); linking `c_missing_facet` fails with the missing-facet
diagnosis. -/
target missing_facet_records pkg : Unit := cRecords pkg #["tests/Missing/c.json"]

lean_lib CMissingFacet where
  srcDir := "tests"
  roots := #[`Missing.Binding]
  extraDepTargets := #[`missing_facet_records]

/-- MUST FAIL (scripts/c-image.sh): see `CMissingFacet`. -/
lean_exe c_missing_facet where
  srcDir := "tests"
  root := `Missing.Main

/-- MUST FAIL (scripts/c-backend.sh): a C compiler option outside `leancAllowlist`, which Lake
would pass to the Lean-generated callers. -/
target flags_records pkg : Unit := cRecords pkg #["tests/Flags/c.json"]

lean_lib CRejectFlags where
  srcDir := "tests"
  roots := #[`Flags.Fine]
  extraDepTargets := #[`flags_records]
  moreLeancArgs := #["-DVX_REJECT_FLAG"]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]
