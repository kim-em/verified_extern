/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Elf
import VerifiedExtern.Hygiene
import Lean.Setup
import Lean.Data.Json
import Lean.Compiler.FFI

/-!
# `verified_extern_c_imagecheck <request.json>`: the link audit at the `clang` level

`lake run verified_extern_imagecheck EXE` (`c/lakefile.lean`) builds what `EXE` links, takes the
digests of every artifact of the linked modules, elaborates each linked module again and requires
the same `.olean` parts and C file, runs the C reader and the unit lister (`--all`) on its root with
those exact artifacts, recompiles every caller object, and writes the request; this executable then
does the rest (PLAN.md, *Merged image check and replay*):

0. **The snapshot.** The inventory, the setup file and the artifacts it names (exactly those) still
   have the digests the script took before the reader read them; they are checked again at the end,
   and the record holds those digests.
1. **The unit objects.** Each linked `verified_extern.o` must have the SHA-256 its facet recorded
   (`unit.json`), and its record the verified symbols and the source hashes that the inventory
   (the bindings of every linked module, as the reader accepted them) gives its module, and the
   compiler (`clang` or `lvcc`) that the manifests of those bindings select; it defines no global
   symbol other than those, each once as a function, and refers to no verified symbol. Every linked
   module with a C binding must have its unit object linked. A link with `-rdynamic` may have no
   `lvcc` unit (its symbols would be exported). For an `lvcc` unit (milestone 1b), its
   AST record must have the digest the facet recorded, and the pinned `lean-cc` (named by the
   request, with the digest the facet recorded) must accept it for the object again
   (`--check-ast-record`), printing the unit digest the facet recorded.
2. **The callers.** Each caller object is byte-identical to its checked recompilation (made by the
   script, which pins its SHA-256 in the request), defines no symbol with a verified prefix, and
   refers only to verified symbols of the inventory.
3. **The link.** It links the image itself, from exactly the unit and caller objects, Lake's
   `-rdynamic` for an executable that supports the interpreter, and the toolchain's own link flags
   (no consumer link argument: the script refuses any), with the checked link profile:
   `-Wl,-z,now`, and `-Wl,--no-gc-sections` last, so that no verified section is discarded (Lake's
   own link passes `--gc-sections`); with the linker's input trace (`--trace`) and map. It links
   into a staging directory.
4. **The inputs.** Every input the linker consumed is a caller object, a unit object, or an input
   of the toolchain's link profile (`toolchainInputs`, `clangInputs`: the startup objects, the Lean
   runtime and libraries, the C, C++ and system libraries). A traced archive member must be a member
   of an archive of those (an ambiguous record, `a(m)` where both `a` and `a(m)` are files, is
   refused). Each toolchain input is read in full (every member of an archive, both symbol tables of
   a shared object), and none may define or refer to a symbol with a verified prefix. The unit and
   caller objects still have the digests checked in 1 and 2.
5. **The image.** Every symbol of the inventory is defined exactly once in the image's symbol
   table, as a function; no other symbol with a verified prefix is global.

The toolchain must be the one this checker was built with (its `lean --githash`, and its own
`clang`), and the toolchain's link flags are derived here from that installation (Lake's
`LeanInstall.ccLinkFlags`), not read from the request.

When every step has passed, it writes `image.json` in the staging directory, then moves the image
to `elf/` and the record next to it (removing both if that fails). The record holds the image's
path (relative to the record's directory, so that the directory can be copied whole) and SHA-256,
the link, every input with its digest, the unit objects and callers, the bindings, and the
inventory and setup files with the digests of every artifact they name, which the replay
(`lake run verified_extern_replay --image EXE`) checks and replays. Before anything else it removes
the outputs of an earlier run, so a run that fails leaves no image and no record.

At the `clang` level nothing ties an object's bytes to the proof: the guarantee is that the C is
proved, and that the image links exactly the units the facet compiled from the proved C, and
callers that Lean compiled from the checked modules. An `lvcc` unit's object is tied to its record's
unit by `lean-cc`'s check; this image check is still the link audit only (the record's `level` is
`clang`), and `lvcc` image-checked, which carries the proof to the linked bytes, is milestone 8.
-/

open Lean VerifiedExternC.Elf

namespace VerifiedExternC.ImageCheck

/-- Whether `s` begins with a verified prefix. -/
def verified (s : String) : Bool :=
  VerifiedExtern.Hygiene.verifiedPrefixes.any (s.startsWith ·)

/-- SHA-256 digests of `files`, by `sha256sum`, in batches. -/
def sha256Files (files : Array String) : IO (Array String) := do
  let mut out := #[]
  for i in [0:(files.size + 255) / 256] do
    let chunk := files.extract (256 * i) (256 * i + 256)
    let r ← IO.Process.output { cmd := "sha256sum", args := chunk }
    unless r.exitCode == 0 do throw <| .userError s!"sha256sum failed: {r.stderr}"
    let lines := (r.stdout.splitOn "\n").filter (· ≠ "")
    unless lines.length == chunk.size do throw <| .userError "sha256sum: unexpected output"
    out := out ++ (lines.map fun l => (l.splitOn " ").headD "").toArray
  return out

def sha256File (f : System.FilePath) : IO String := return (← sha256Files #[f.toString])[0]!

def fail {α} (msg : String) : ExceptT String IO α := throw s!"verified_extern_imagecheck: {msg}"

def parseFile (what : String) (f : System.FilePath) : ExceptT String IO Json := do
  let text ← match ← (IO.FS.readFile f).toBaseIO with
    | .ok t => pure t
    | .error e => fail s!"cannot read {what} {f}: {e}"
  match Json.parse text with
  | .ok j => pure j
  | .error e => fail s!"{what} {f} is not JSON: {e}"

def lift {α} (what : String) (x : Except String α) : ExceptT String IO α :=
  match x with
  | .ok a => pure a
  | .error e => fail s!"{what}: {e}"

/-- A binding of the inventory. -/
structure Binding where
  module : String
  decl : String
  symbol : String
  spec : String
  specTypeHash : String
  sourceHashes : Array String
  /-- The compiler its manifest selects (`clang` or `lvcc`). -/
  compiler : String

def Binding.toJson (b : Binding) : Json :=
  Json.mkObj [("module", b.module), ("decl", b.decl), ("symbol", b.symbol), ("spec", b.spec),
    ("specTypeHash", b.specTypeHash), ("sourceHashes", Lean.toJson b.sourceHashes),
    ("compiler", b.compiler)]

def readInventory (f : System.FilePath) : ExceptT String IO (Array Binding) := do
  let j ← parseFile "the inventory" f
  lift s!"the inventory {f}" do
    (← j.getArr?).mapM fun r => do
      let us ← (← r.getObjVal? "units").getArr?
      let module ← r.getObjValAs? String "module"
      let decl ← r.getObjValAs? String "decl"
      let symbol ← r.getObjValAs? String "symbol"
      let spec ← r.getObjValAs? String "spec"
      let specTypeHash ← r.getObjValAs? String "specTypeHash"
      let sourceHashes ← us.mapM (·.getObjValAs? String "sourceHash")
      let compiler ← r.getObjValAs? String "compiler"
      return ({ module, decl, symbol, spec, specTypeHash, sourceHashes, compiler } : Binding)

/-- The problem of an allowlisted input's symbols, if any: a symbol with a verified prefix. -/
def symbolsProblem? (what : String) (f : File) : Option String :=
  (f.syms ++ f.dynsyms).findSome? fun s =>
    if verified s.name then
      some s!"{what} {if s.shndx == 0 then "refers to" else "defines"} `{s.name}`, which has a \
        verified prefix; only the C units define verified symbols, and only checked callers refer \
        to them"
    else none

/-- The audit of an allowlisted toolchain input `p` (step 4): its every symbol; for an archive,
also that every member the linker reports taking from it (`traced`) is one of its members. -/
def auditToolchainInput (p : String) (traced : Array String) : IO (Except String Unit) := do
  let b ← IO.FS.readBinFile p
  if isElf b then
    unless traced.isEmpty do
      return .error s!"the linker reports members {traced.toList} of {p}, which is not an archive"
    match read b with
    | .error e => return .error s!"the toolchain input {p} is not an ELF file it can read: {e}"
    | .ok f => return match symbolsProblem? s!"the toolchain input {p}" f with
      | some why => .error why
      | none => .ok ()
  match archiveMembers b with
  | .error e => return .error s!"the toolchain input {p} is neither ELF nor an archive: {e}"
  | .ok ms =>
    for t in traced do
      unless ms.any (·.1 == t) do
        return .error s!"the linker reports the member `{t}` of the archive {p}, which has no \
          member of that name"
    for (n, data) in ms do
      unless isElf data do
        return .error s!"the member `{n}` of the toolchain archive {p} is not an ELF object"
      match read data with
      | .error e => return .error s!"the member `{n}` of {p} cannot be read: {e}"
      | .ok f =>
        if let some why := symbolsProblem? s!"the member `{n}` of the toolchain archive {p}" f then
          return .error why
    return .ok ()

/-- The inputs of the toolchain's link profile (`LeanInstall.ccLinkFlags`, with clang's startup
files) that the link may consume, by path relative to the toolchain's `lib` directory: the startup
objects, the Lean runtime and libraries, and the C, C++ and system libraries it names. -/
def toolchainInputs : List String :=
  ["Scrt1.o", "crt1.o", "crti.o", "crtn.o",
   "lean/libInit.a", "lean/libStd.a", "lean/libLean.a", "lean/libLake.a", "lean/libleanrt.a",
   "lean/libleancpp.a", "lean/libcadical.a", "lean/libLeanExport.a",
   "libgmp.a", "libunwind.a", "libuv.a", "libssl.a", "libcrypto.a", "libc++.a", "libc++abi.a",
   "glibc/libc.so", "glibc/libc_nonshared.a", "glibc/ld.so", "glibc/libpthread.so",
   "glibc/libpthread_nonshared.a", "glibc/libdl.so", "glibc/librt.so", "glibc/libm.so"]

/-- Clang's startup files and builtins, in `clang/<version>/lib/x86_64-unknown-linux-gnu/`. -/
def clangInputs : List String :=
  ["clang_rt.crtbegin.o", "clang_rt.crtend.o", "libclang_rt.builtins.a"]

/-- Whether the real path `p` is an input of the link profile of the toolchain whose `lib`
directory has the real path `lib` (`toolchainInputs`, `clangInputs`). -/
def allowlisted (lib p : String) : Bool :=
  match p.dropPrefix? (lib ++ "/") with
  | none => false
  | some rel =>
    let rel := rel.toString
    toolchainInputs.contains rel ||
      match rel.splitOn "/" with
      | ["clang", v, "lib", "x86_64-unknown-linux-gnu", f] =>
        !v.isEmpty && v.all Char.isDigit && clangInputs.contains f
      | _ => false

def run (reqFile : System.FilePath) : ExceptT String IO Unit := do
  let req ← parseFile "the request" reqFile
  let field (k : String) : ExceptT String IO String :=
    lift "the request" (req.getObjValAs? String k)
  let schema ← field "schema"
  unless schema == "verified_extern.c.imagecheck-request-1" do
    fail s!"{reqFile} is not an image-check request (schema `{schema}`)"
  let dir : System.FilePath := ← field "dir"
  let name ← field "name"
  let cc ← field "cc"
  let sysroot ← field "sysroot"
  let invFile : System.FilePath := ← field "inventory"
  let setupFile : System.FilePath := ← field "setup"
  -- The digests of the inventory, the setup file and every artifact it names, taken by the script
  -- before the reader read them: the record holds these, and the files must still have them.
  let invSha ← field "inventorySha256"
  let setupSha ← field "setupSha256"
  let snapshot ← lift "the request" do
    (← (← req.getObjVal? "artifacts").getArr?).mapM fun a => do
      return ((← a.getObjValAs? String "module" : String),
        (← a.getObjValAs? String "path" : String),
        (← a.getObjValAs? String "sha256" : String))
  -- No output of an earlier run survives a failure of this one.
  for f in [dir / "image.json", dir / "replay.json"] do
    if ← f.pathExists then IO.FS.removeFile f
  for d in [dir / "elf", dir / "stage", dir / "replay"] do
    if ← d.pathExists then IO.FS.removeDirAll d
  -- Every field the record needs, before anything is linked.
  let target ← lift "the request" (req.getObjVal? "target")
  let toolchain ← lift "the request" (req.getObjVal? "toolchain")
  let sharedLean ← lift "the request" (req.getObjValAs? Bool "sharedLean")
  unless (← sha256File invFile) == invSha && (← sha256File setupFile) == setupSha do
    fail s!"the inventory {invFile} or the setup file {setupFile} changed after the reader read \
      them"
  -- The toolchain is the one this checker was built with: its `lean` has this checker's githash,
  -- and the compiler is its own `clang`. The link flags are derived from it below, not read from
  -- the request.
  let githash ← lift "the request" (toolchain.getObjValAs? String "githash")
  let leanCmd := (System.FilePath.mk sysroot / "bin" / "lean").toString
  let leanOut ← (IO.Process.output { cmd := leanCmd, args := #["--githash"] }).toBaseIO
  let sysrootHash := match leanOut with
    | .ok o => if o.exitCode == 0 then o.stdout.trimAscii.toString else ""
    | .error _ => ""
  unless githash == Lean.githash && sysrootHash == Lean.githash do
    fail s!"the request's toolchain ({githash}, at {sysroot}, whose `lean` reports \
      `{sysrootHash}`) is not the one this checker was built with ({Lean.githash})"
  unless cc == (System.FilePath.mk sysroot / "bin" / "clang").toString do
    fail s!"the request's C compiler `{cc}` is not the toolchain's `clang`"
  -- The snapshot names exactly the setup's artifacts.
  let setup ← parseFile "the setup" setupFile
  let arts ← lift s!"the setup {setupFile}" do
    let .obj m ← setup.getObjVal? "importArts" | throw "no `importArts`"
    return m.toArray.map fun ⟨k, v⟩ => (k, v)
  let mut artFiles : Array (String × String) := #[]
  for (m, a) in arts do
    let fs ← lift s!"the setup {setupFile}" do
      let arrs : Array (Array String) ← fromJson? a
      return arrs.flatten
    for f in fs do artFiles := artFiles.push (m, f)
  let sortA (a : Array (String × String)) := a.qsort fun x y => x.2 < y.2
  unless sortA artFiles == sortA (snapshot.map fun (m, p, _) => (m, p)) do
    fail "the request's artifact digests do not cover exactly the artifacts of the setup file"
  let bindings ← readInventory invFile
  let symbols := bindings.map (·.symbol)
  -- 1. The unit objects, against their facet records and the inventory.
  let unitsJ ← lift "the request" do (← req.getObjVal? "units").getArr?
  -- The pinned `lean-cc`, for `lvcc` units: the request names it, with its digest.
  let leanCc? : Option (String × String) := (do
    let l ← (req.getObjVal? "leanCc").toOption
    return ((← (l.getObjValAs? String "path").toOption), ← (l.getObjValAs? String "sha256").toOption))
  let mut units : Array (String × String × String × Array String) := #[]
  let mut unitInfo : Array (List (String × Json)) := #[]
  for u in unitsJ do
    let (m, o, r) ← lift "the request" do
      return ((← u.getObjValAs? String "module" : String),
        (← u.getObjValAs? String "object" : String), (← u.getObjValAs? String "record" : String))
    let rec_ ← parseFile s!"the facet record of `{m}`" r
    let (rschema, rmod, rsha, rsyms, rhashes) ← lift s!"the facet record {r}" do
      return ((← rec_.getObjValAs? String "schema" : String),
        (← rec_.getObjValAs? String "module" : String),
        (← rec_.getObjValAs? String "sha256" : String),
        (← rec_.getObjValAs? (Array String) "symbols"),
        ← (← (← rec_.getObjVal? "units").getArr?).mapM (·.getObjValAs? String "sourceHash"))
    unless rschema == "verified_extern.c.unit-3" && rmod == m do
      fail s!"{r} is not the facet record of `{m}`"
    let compiler ← lift s!"the facet record {r}" (rec_.getObjValAs? String "compiler")
    let sha ← sha256File o
    unless sha == rsha do
      fail s!"the unit object {o} of `{m}` does not have the SHA-256 its facet recorded ({rsha}; \
        it is {sha} now): it changed after the `verified_extern.o` facet compiled it; rebuild \
        and run the image check again"
    let mine := bindings.filter (·.module == m)
    let sort (a : Array String) := a.qsort (· < ·)
    unless sort rsyms == sort (mine.map (·.symbol)) do
      fail s!"the facet record of `{m}` lists the symbols {rsyms.toList}, but the inventory binds \
        {(mine.map (·.symbol)).toList} in `{m}`"
    for b in mine do
      unless b.sourceHashes == rhashes do
        fail s!"the unit of `{b.decl}` has the source hashes {b.sourceHashes.toList} in its \
          manifest, but the facet compiled bytes with {rhashes.toList}"
      unless b.compiler == compiler do
        fail s!"the manifest of `{b.decl}` selects the compiler `{b.compiler}`, but the facet \
          compiled the unit of `{m}` with `{compiler}`"
    let mut info : List (String × Json) := [("compiler", (compiler : Json))]
    if compiler == "lvcc" then
      let (recFile, recSha, unitSha, lccSha) ← lift s!"the facet record {r}" do
        let l ← rec_.getObjVal? "lvcc"
        return ((← l.getObjValAs? String "record" : String),
          (← l.getObjValAs? String "recordSha256" : String),
          (← l.getObjValAs? String "unitSha256" : String),
          (← (← l.getObjVal? "leanCc").getObjValAs? String "sha256" : String))
      unless (← sha256File recFile) == recSha do
        fail s!"the AST record {recFile} of `{m}` does not have the SHA-256 its facet recorded \
          ({recSha}): it changed after the `verified_extern.o` facet checked it"
      let some (lcc, lccReqSha) := leanCc?
        | fail s!"`{m}` is compiled by lean-cc (`lvcc`), but the request names no `leanCc`"
      unless lccReqSha == lccSha && (← sha256File lcc) == lccSha do
        fail s!"the lean-cc {lcc} is not the one that compiled the unit of `{m}` (its facet \
          recorded {lccSha})"
      let xdg := dir / "lvcc-xdg"
      IO.FS.createDirAll xdg
      let lccEnv := #[("LC_ALL", some "C"), ("PATH", some "/usr/bin:/bin"),
        ("XDG_CACHE_HOME", some xdg.toString)]
      let chk ← IO.Process.output {
        cmd := lcc, args := #[s!"--check-ast-record={recFile}", o], env := lccEnv,
        inheritEnv := false }
      unless chk.exitCode == 0 do
        fail s!"lean-cc refuses the AST record {recFile} for the unit object {o} of `{m}`:\n\
          {chk.stdout}{chk.stderr}"
      unless (chk.stdout.splitOn s!"(unit SHA-256 {unitSha})").length == 2 do
        fail s!"lean-cc's check of the AST record of `{m}` does not print the unit digest its \
          facet recorded ({unitSha}): {chk.stdout}"
      info := info ++ [("record", (recFile : Json)), ("recordSha256", recSha),
        ("unitSha256", unitSha), ("leanCcSha256", lccSha)]
    unitInfo := unitInfo.push info
    let f ← match read (← IO.FS.readBinFile o) with
      | .ok f => pure f
      | .error e => fail s!"the unit object {o} of `{m}` cannot be read: {e}"
    for s in f.syms do
      if s.shndx == 0 && s.name != "" && verified s.name then
        fail s!"the unit object of `{m}` refers to the verified symbol `{s.name}`"
      if s.shndx != 0 && s.bind != 0 && !rsyms.contains s.name then
        fail s!"the unit object of `{m}` defines the global symbol `{s.name}`, which is not one \
          of its verified symbols"
    for s in rsyms do
      let defs := f.syms.filter fun e => e.name == s && e.shndx != 0 && e.bind == 1 && e.type == 2
      unless defs.size == 1 do
        fail s!"the unit object of `{m}` does not define `{s}` once, as a global function"
    units := units.push (m, o, sha, rsyms)
  for b in bindings do
    unless units.any (·.1 == b.module) do
      fail s!"`{b.module}` binds `{b.decl}` to the C symbol `{b.symbol}`, but no \
        `verified_extern.o` object of it is linked: the native facets of its library (or \
        executable) omit `verified_extern.o` (see the consumer setup in verified_extern's \
        `c/lakefile.lean`)"
  -- 2. The callers.
  let callersJ ← lift "the request" do (← req.getObjVal? "callers").getArr?
  let mut callers : Array (String × String × String × String) := #[]
  for c in callersJ do
    let (m, o, re, reSha, cFile) ← lift "the request" do
      return ((← c.getObjValAs? String "module" : String),
        (← c.getObjValAs? String "object" : String),
        (← c.getObjValAs? String "recompiled" : String),
        (← c.getObjValAs? String "recompiledSha256" : String),
        (← c.getObjValAs? String "c" : String))
    let bytes ← IO.FS.readBinFile o
    -- The recompilation is the one the script made from the checked C file: its digest is pinned
    -- in the request, so replacing both files with other matching bytes is refused too.
    unless (← sha256File re) == reSha do
      fail s!"the checked recompilation {re} of `{m}` is not the one the image check made (its \
        SHA-256 was {reSha})"
    unless bytes == (← IO.FS.readBinFile re) do
      fail s!"the caller object {o} of `{m}` is not its checked recompilation {re}"
    let f ← match read bytes with
      | .ok f => pure f
      | .error e => fail s!"the caller object {o} of `{m}` cannot be read: {e}"
    for s in f.syms do
      if verified s.name then
        if s.shndx != 0 then
          fail s!"the caller object of `{m}` defines `{s.name}`, which has a verified prefix"
        unless symbols.contains s.name do
          fail s!"the caller object of `{m}` refers to `{s.name}`, which has a verified prefix \
            but is not a symbol of a binding the reader checked in this image"
    callers := callers.push (m, o, ← sha256File o, cFile)
  -- 3. The checked link, from the checked objects and the toolchain's own link flags only: no
  -- argument of the consumer's (a `moreLinkArgs` could name a linker script or `--wrap` a verified
  -- symbol, which neither the input trace nor the image's symbols would show). It writes to a
  -- staging directory; the image moves to `elf/` only once every check has passed.
  let objects ← lift "the request" (req.getObjValAs? (Array String) "objects")
  let checkedObjs := units.map (·.2.1) ++ callers.map (·.2.1)
  unless objects.qsort (· < ·) == checkedObjs.qsort (· < ·) do
    fail "the request's link objects are not exactly its caller and unit objects"
  let exeOnly ← lift "the request" (req.getObjValAs? (Array String) "exeOnlyLinkArgs")
  unless exeOnly == #[] || exeOnly == #["-rdynamic"] do
    fail s!"the executable's own link arguments are {exeOnly.toList}, not Lake's"
  -- lean-cc cannot give the verified symbols hidden visibility, so `-rdynamic` would export them.
  if exeOnly == #["-rdynamic"] then
    let isLvcc (info : List (String × Json)) : Bool :=
      match info.lookup "compiler" with | some (.str "lvcc") => true | _ => false
    if let some ((m, _, _, _), _) := (units.zip unitInfo).find? (isLvcc ·.2) then
      fail s!"the link exports its symbols (`-rdynamic`, for `supportInterpreter`), but the unit \
        of `{m}` is compiled by lean-cc (`lvcc`), which cannot give its verified symbols hidden \
        visibility"
  -- The toolchain's own link flags (Lake's `LeanInstall.ccLinkFlags` for its bundled `clang`),
  -- from the runtime this checker is linked with, which is the pinned toolchain's (checked above).
  let toolchainArgs := #["-L", (System.FilePath.mk sysroot / "lib" / "lean").toString] ++
    Lean.Compiler.FFI.getInternalLinkerFlags sysroot ++
    Lean.Compiler.FFI.getLinkerFlags' (linkStatic := !sharedLean)
  let lakeArgs := objects ++ exeOnly ++ toolchainArgs
  IO.FS.createDirAll (dir / "stage")
  let out := dir / "stage" / name
  let profile := #["-Wl,-z,now"]
  let diag := #["-Wl,--trace", s!"-Wl,-Map={dir / "link.map"}"]
  -- `--no-gc-sections` last: the last of `--gc-sections` (Lake's) and it wins.
  let all := lakeArgs ++ diag ++ profile ++ #["-Wl,--no-gc-sections"]
  let rsp := dir / "link.rsp"
  IO.FS.writeFile rsp <| "".intercalate <| all.toList.map fun a =>
    let esc := a.foldl (fun s c =>
      if c == '\\' || c == '"' then (s.push '\\').push c else s.push c) ""
    "\"" ++ esc ++ "\"\n"
  let cmd := #[cc, "-o", out.toString, s!"@{rsp}"]
  let res ← IO.Process.output { cmd := cc, args := cmd.extract 1 cmd.size }
  IO.FS.writeFile (dir / "link.out") res.stdout
  IO.FS.writeFile (dir / "link.err") res.stderr
  unless res.exitCode == 0 do fail s!"the checked link failed:\n{res.stderr}"
  -- 4. The inputs (`--trace`: one per line, an archive member as `lib.a(member)`).
  let lib ← IO.FS.realPath (System.FilePath.mk sysroot / "lib")
  let unitReal ← units.mapM fun (_, o, _, _) => return (← IO.FS.realPath o).toString
  let callerReal ← callers.mapM fun (_, o, _, _) => return (← IO.FS.realPath o).toString
  let mut inputs : Array String := #[]
  let mut members : Std.HashMap String (Array String) := {}
  for line in res.stdout.splitOn "\n" do
    if line.isEmpty then continue
    -- `a(m)` is the member `m` of the archive `a` if `a` is a file; if `a(m)` is a file too, the
    -- record is ambiguous and refused.
    let parts := line.splitOn "("
    let archive? : Option (String × String) :=
      if line.endsWith ")" && parts.length > 1 then
        some ("(".intercalate parts.dropLast, (parts.getLast!.dropEnd 1).toString)
      else none
    let whole ← System.FilePath.pathExists line
    let (file, member?) ← match archive? with
      | some (a, m) =>
        if ← System.FilePath.pathExists a then
          if whole then fail s!"the linker's input record `{line}` is ambiguous: both it and `{a}` \
            are files"
          pure (a, some m)
        else pure (line, none)
      | none => pure (line, none)
    unless ← System.FilePath.pathExists file do
      fail s!"the linker reports the input `{line}`, which is not a file"
    let real := (← IO.FS.realPath file).toString
    unless inputs.contains real do inputs := inputs.push real
    if let some mem := member? then
      members := members.insert real ((members.getD real #[]).push mem)
  let mut kinds : Array String := #[]
  let mut toAudit : Array String := #[]
  for p in inputs do
    if unitReal.contains p then kinds := kinds.push "unit"
    else if callerReal.contains p then kinds := kinds.push "caller"
    else if allowlisted lib.toString p then
      kinds := kinds.push "toolchain"; toAudit := toAudit.push p
    else
      fail s!"the link consumed {p}, which is neither a caller object, a unit object recorded by \
        the `verified_extern.o` facet, nor an allowlisted input of the Lean toolchain ({lib})"
  for (p, (m, _, _, _)) in unitReal.zip units do
    unless inputs.contains p do fail s!"the link did not consume the unit object of `{m}`"
  for (p, (m, _, _, _)) in callerReal.zip callers do
    unless inputs.contains p do fail s!"the link did not consume the caller object of `{m}`"
  -- An archive member may only come from an archive of the toolchain.
  for (p, _) in members.toList do
    unless toAudit.contains p do fail s!"the link took archive members from {p}, not an archive"
  let tasks ← toAudit.mapM fun p => IO.asTask (auditToolchainInput p (members.getD p #[]))
  for t in tasks do
    match t.get with
    | .ok (.ok ()) => pure ()
    | .ok (.error why) => fail why
    | .error e => fail s!"cannot read a toolchain input: {e}"
  let hashes ← sha256Files inputs
  -- The checked objects are the ones linked.
  for ((p, (m, _, sha, _))) in unitReal.zip units do
    unless (inputs.zip hashes).any (· == (p, sha)) do
      fail s!"the unit object of `{m}` changed during the check"
  for ((p, (m, _, sha, _))) in callerReal.zip callers do
    unless (inputs.zip hashes).any (· == (p, sha)) do
      fail s!"the caller object of `{m}` changed during the check"
  -- 5. The image.
  let imageBytes ← IO.FS.readBinFile out
  let img ← match read imageBytes with
    | .ok f => pure f
    | .error e => fail s!"the image {out} cannot be read: {e}"
  unless img.etype == 2 || img.etype == 3 do fail s!"the image {out} is not an executable"
  for s in symbols do
    let defs := img.syms.filter fun e => e.name == s && e.shndx != 0
    unless defs.size == 1 && defs.all (·.type == 2) do
      fail s!"the image does not define the verified symbol `{s}` exactly once, as a function \
        ({defs.size} definitions): was its section discarded?"
  for e in img.syms do
    if e.bind != 0 && verified e.name && !symbols.contains e.name then
      fail s!"the image has the global symbol `{e.name}`, which has a verified prefix but is not \
        a symbol of the inventory"
  -- The artifacts the reader read still have the digests taken before it read them, and so do the
  -- inventory and the setup file.
  let now ← sha256Files (snapshot.map (·.2.1))
  for ((_, p, h), h') in snapshot.zip now do
    unless h == h' do
      fail s!"the artifact {p} changed after the reader read it (its SHA-256 was {h}, and is {h'})"
  unless (← sha256File invFile) == invSha && (← sha256File setupFile) == setupSha do
    fail s!"the inventory {invFile} or the setup file {setupFile} changed during the check"
  -- Every check has passed. The record is written in the staging directory first; then the image
  -- moves to `elf/` and the record next to it. If publishing fails, neither is left behind.
  let imageSha ← sha256File out
  let obj := Json.mkObj
  let record := obj [("schema", "verified_extern.c.image-1"), ("status", "image-checked"),
    ("level", "clang"), ("target", target), ("toolchain", toolchain),
    ("image", s!"elf/{name}"), ("sha256", imageSha),
    ("link", obj [("command", Lean.toJson cmd), ("arguments", Lean.toJson all),
      ("profile", Lean.toJson (profile.push "-Wl,--no-gc-sections"))]),
    ("inputs", Json.arr <| ((inputs.zip hashes).zip kinds).map fun ((p, h), k) =>
      obj [("path", p), ("sha256", h), ("kind", k),
        ("members", Lean.toJson (members.getD p #[]))]),
    ("units", Json.arr <| (units.zip unitInfo).map fun ((m, o, h, syms), info) =>
      obj ([("module", (m : Json)), ("object", o), ("sha256", h), ("symbols", Lean.toJson syms)] ++
        info)),
    ("callers", Json.arr <| callers.map fun (m, o, h, c) =>
      obj [("module", m), ("object", o), ("sha256", h), ("c", c)]),
    ("bindings", Json.arr (bindings.map (·.toJson))),
    ("inventory", obj [("path", invFile.toString), ("sha256", invSha)]),
    ("setup", obj [("path", setupFile.toString), ("sha256", setupSha)]),
    ("artifacts", Json.arr <| snapshot.map fun (m, f, h) =>
      obj [("module", m), ("path", f), ("sha256", h)])]
  let stagedRecord := dir / "stage" / "image.json"
  IO.FS.writeFile stagedRecord (record.pretty ++ "\n")
  let published := dir / "elf" / name
  let publish : IO (Except String Unit) := do
    IO.FS.createDirAll (dir / "elf")
    IO.FS.rename out published
    unless (← sha256File published) == imageSha do
      return .error s!"the image {published} changed while it was published"
    IO.FS.rename stagedRecord (dir / "image.json")
    IO.FS.removeDirAll (dir / "stage")
    return .ok ()
  let unpublish : IO Unit := do
    for f in [dir / "image.json"] do
      if ← f.pathExists then IO.FS.removeFile f
    if ← (dir / "elf").pathExists then IO.FS.removeDirAll (dir / "elf")
  match ← publish.toBaseIO with
  | .ok (.ok ()) => pure ()
  | .ok (.error why) => unpublish; fail why
  | .error e => unpublish; fail s!"cannot publish the image: {e}"
  let out := published
  IO.println s!"verified_extern_imagecheck: {name}: {units.size} unit object(s) with \
    {symbols.size} verified symbol(s), {callers.size} caller object(s), {toAudit.size} toolchain \
    input(s) audited; the checked image is {out}"

end VerifiedExternC.ImageCheck

def main (args : List String) : IO UInt32 := do
  let [req] := args
    | IO.eprintln "usage: verified_extern_c_imagecheck <request.json>"; return 2
  match ← (VerifiedExternC.ImageCheck.run req).run.toBaseIO with
  | .ok (.ok ()) => return 0
  | .ok (.error e) => IO.eprintln e; return 1
  | .error e => IO.eprintln s!"verified_extern_imagecheck: {e}"; return 1
