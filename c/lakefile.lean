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

For a module `M`, `verified_extern_c_units` lists the C bindings whose manifests `M` holds, with
their frozen unit. Milestone 1 allows one unit per module (Lake's `nativeFacets` gives one file per
facet). The facet writes the unit's frozen bytes and compiles them with the toolchain's clang at
the pinned flags, after EmitC's declaration of each bound symbol (`-Wmissing-prototypes
-Werror`), so a definition of another type, or of a symbol with no declaration, fails the build.
The object's global definitions must then be exactly the unit's verified symbols (PLAN.md,
*Every entry into the C units is admitted*). A module with no C binding gets an empty object.

It runs on every build, from the module's fresh build result: nothing is cached as evidence.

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

module_facet verified_extern.o (mod : Module) : FilePath := do
  let exeJob ← (← cExe `verified_extern_c_units).exe.fetch
  let artsJob ← mod.elabArts.fetch
  let dir := mod.pkg.buildDir / "verified_extern" / mod.name.toString
  let lean ← getLeanInstall
  let env ← getAugmentedEnv
  (exeJob.zipWith (·, ·) artsJob).mapM fun (exe, _) => do
    if ← dir.pathExists then IO.FS.removeDirAll dir
    IO.FS.createDirAll dir
    let unitsFile := dir / "units.json"
    proc { cmd := exe.toString, args := #[mod.name.toString, unitsFile.toString], env }
      (quiet := true)
    let recs ← match Lean.Json.parse (← IO.FS.readFile unitsFile) with
      | .ok (.arr rs) => pure rs
      | _ => error s!"verified_extern: cannot read {unitsFile}"
    let field (r : Lean.Json) (k : String) : JobM String :=
      match r.getObjValAs? String k with
      | .ok s => pure s
      | .error _ => error s!"verified_extern: {unitsFile}: a record has no `{k}`"
    let oFile := dir / "verified_extern.o"
    let cFile := dir / "unit.c"
    let mut syms := #[]
    let mut decls := "#include <lean/lean.h>\n"
    let mut unit? : Option (String × String × String) := none
    for r in recs do
      let sym ← field r "symbol"
      syms := syms.push sym
      decls := decls ++ (← field r "cPrototype") ++ "\n"
      let us := (r.getObjValAs? (Array Lean.Json) "units").toOption.getD #[]
      let some u := us[0]? | error s!"verified_extern: `{sym}` names no unit"
      let this := (← field u "const", ← field u "file", ← field u "source")
      match unit? with
      | none => unit? := some this
      | some (c, _, _) =>
        unless c == this.1 do
          error s!"verified_extern: `{mod.name}` binds symbols of the units `{c}` and \
            `{this.1}`; milestone 1 allows one frozen unit per module"
    match unit? with
    | none => IO.FS.writeFile cFile "/* no verified C unit */\n"
    | some (_, _, source) => IO.FS.writeFile cFile source
    let declsFile := dir / "decls.h"
    IO.FS.writeFile declsFile decls
    -- The toolchain's `lean.h` and its own C flags (`lean.ccFlags`: its sysroot, and its
    -- freestanding headers only, `-nostdinc`), as Lake compiles the Lean-generated callers; then
    -- the pinned flags.
    proc { cmd := lean.cc.toString, args := #["-c", "-o", oFile.toString, cFile.toString,
      "-I", lean.includeDir.toString] ++
      lean.ccFlags ++ #["-include", declsFile.toString,
      "-Wall", "-Wmissing-prototypes", "-Werror"] ++ pinnedFlags } (quiet := true)
    -- Every global definition of the object is one of the unit's verified symbols, and each of
    -- them is defined.
    let nm ← runOut "nm" #["-g", "--defined-only", "-P", oFile.toString]
    let defined := (nm.splitOn "\n").filterMap fun l => (l.splitOn " ").head?.filter (· ≠ "")
    for d in defined do
      unless syms.contains d do
        error s!"verified_extern: the C unit of `{mod.name}` defines the global symbol `{d}`, \
          which is not one of its verified symbols {syms.toList}; make it `static`"
    for s in syms do
      unless defined.contains s do
        error s!"verified_extern: the C unit of `{mod.name}` does not define `{s}`"
    let bytes ← IO.FS.readBinFile oFile
    setTrace (.ofHash (Hash.ofByteArray bytes) s!"verified_extern object of {mod.name}")
    return oFile

/-! ## Examples (milestone 1's exit): SipHash-1-3 and FNV-1a on a word -/

/-- The examples' C units: a change re-elaborates the modules that freeze them. -/
input_dir example_sources where
  path := "examples/Examples"
  filter := .extension (.mem #["c"])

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
`Reject.Lvcc`, `Reject.NotScalar`) are elaborated by the script alone. -/

input_dir reject_sources where
  path := "tests/Reject"
  filter := .extension (.mem #["c"])

lean_lib CRejectFacet where
  srcDir := "tests"
  roots := #[`Reject.WrongType, `Reject.ExtraGlobal, `Reject.Undefined]
  needs := #[reject_sources]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]
