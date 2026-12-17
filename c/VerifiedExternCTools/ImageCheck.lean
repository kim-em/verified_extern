/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Elf
import VerifiedExtern.Hygiene
import Lean.Setup
import Lean.Data.Json

/-!
# `verified_extern_c_imagecheck <request.json>`: the link audit at the `clang` level

`lake run verified_extern_imagecheck EXE` (`c/lakefile.lean`) builds what `EXE` links, runs the C
reader and the unit lister (`--all`) on its root with the exact artifacts of the build, recompiles
every caller object, and writes the request; this executable then does the rest (PLAN.md, *Merged
image check and replay*):

1. **The unit objects.** Each linked `verified_extern.o` must have the SHA-256 its facet recorded
   (`unit.json`), and its record the verified symbols and the source hashes that the inventory
   (the bindings of every linked module, as the reader accepted them) gives its module; it defines
   no global symbol other than those, each once as a function, and refers to no verified symbol.
   Every linked module with a C binding must have its unit object linked.
2. **The callers.** Each caller object is byte-identical to its checked recompilation (made by the
   script), defines no symbol with a verified prefix, and refers only to verified symbols of the
   inventory.
3. **The link.** It links the image itself, with Lake's arguments for the executable and the
   checked link profile: `-Wl,-z,now`, and `-Wl,--no-gc-sections` last, so that no verified section
   is discarded (Lake's own link passes `--gc-sections`); with the linker's input trace (`--trace`)
   and map.
4. **The inputs.** Every input the linker consumed (archive members included) is a caller object,
   a unit object, or an allowlisted input of the Lean toolchain: a startup object, or an archive or
   shared object under the toolchain's `lib` (the Lean runtime, the C and C++ libraries). Each
   allowlisted input is read in full (every member of an archive, both symbol tables of a shared
   object), and none may define or refer to a symbol with a verified prefix. The unit and caller
   objects still have the digests checked in 1 and 2.
5. **The image.** Every symbol of the inventory is defined exactly once in the image's symbol
   table, as a function; no other symbol with a verified prefix is global.

It then writes `image.json`: the image's path (relative to the record's directory, so that the
directory can be copied whole) and SHA-256, the link, every input with its digest, the unit
objects and callers, the bindings, and the inventory and setup files with the digests of every
artifact they name, which the replay (`lake run verified_extern_replay --image EXE`) checks and
replays. Before anything else it removes the outputs of an earlier run, so a run that fails leaves
no image and no record.

At the `clang` level nothing ties an object's bytes to the proof: the guarantee is that the C is
proved, and that the image links exactly the units the facet compiled from the proved C, and
callers that Lean compiled from the checked modules.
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

def Binding.toJson (b : Binding) : Json :=
  Json.mkObj [("module", b.module), ("decl", b.decl), ("symbol", b.symbol), ("spec", b.spec),
    ("specTypeHash", b.specTypeHash), ("sourceHashes", Lean.toJson b.sourceHashes)]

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
      return ({ module, decl, symbol, spec, specTypeHash, sourceHashes } : Binding)

/-- The problem of an allowlisted input's symbols, if any: a symbol with a verified prefix. -/
def symbolsProblem? (what : String) (f : File) : Option String :=
  (f.syms ++ f.dynsyms).findSome? fun s =>
    if verified s.name then
      some s!"{what} {if s.shndx == 0 then "refers to" else "defines"} `{s.name}`, which has a \
        verified prefix; only the C units define verified symbols, and only checked callers refer \
        to them"
    else none

/-- The audit of an allowlisted toolchain input `p` (step 4): its every symbol. -/
def auditToolchainInput (p : String) : IO (Except String Unit) := do
  let b ← IO.FS.readBinFile p
  if isElf b then
    match read b with
    | .error e => return .error s!"the toolchain input {p} is not an ELF file it can read: {e}"
    | .ok f => return match symbolsProblem? s!"the toolchain input {p}" f with
      | some why => .error why
      | none => .ok ()
  match archiveMembers b with
  | .error e => return .error s!"the toolchain input {p} is neither ELF nor an archive: {e}"
  | .ok ms =>
    for (n, data) in ms do
      unless isElf data do
        return .error s!"the member `{n}` of the toolchain archive {p} is not an ELF object"
      match read data with
      | .error e => return .error s!"the member `{n}` of {p} cannot be read: {e}"
      | .ok f =>
        if let some why := symbolsProblem? s!"the member `{n}` of the toolchain archive {p}" f then
          return .error why
    return .ok ()

/-- The startup objects of the toolchain that the link may consume. -/
def startupObjects : List String :=
  ["Scrt1.o", "crt1.o", "crti.o", "crtn.o", "clang_rt.crtbegin.o", "clang_rt.crtend.o"]

/-- Whether the real path `p` is an allowlisted input of the toolchain whose `lib` directory has the
real path `lib`: a startup object, an archive, or a shared object under it. -/
def allowlisted (lib p : String) : Bool :=
  p.startsWith (lib ++ "/") &&
    let base := (p.splitOn "/").getLast!
    startupObjects.contains base || base.endsWith ".a" || base.endsWith ".so" ||
      (base.splitOn ".so.").length > 1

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
  -- No output of an earlier run survives a failure of this one.
  for f in [dir / "image.json", dir / "replay.json"] do
    if ← f.pathExists then IO.FS.removeFile f
  for d in [dir / "elf", dir / "replay"] do
    if ← d.pathExists then IO.FS.removeDirAll d
  let bindings ← readInventory invFile
  let symbols := bindings.map (·.symbol)
  -- 1. The unit objects, against their facet records and the inventory.
  let unitsJ ← lift "the request" do (← req.getObjVal? "units").getArr?
  let mut units : Array (String × String × String × Array String) := #[]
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
    unless rschema == "verified_extern.c.unit-1" && rmod == m do
      fail s!"{r} is not the facet record of `{m}`"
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
    let (m, o, re, cFile) ← lift "the request" do
      return ((← c.getObjValAs? String "module" : String),
        (← c.getObjValAs? String "object" : String),
        (← c.getObjValAs? String "recompiled" : String), (← c.getObjValAs? String "c" : String))
    let bytes ← IO.FS.readBinFile o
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
  -- 3. The checked link.
  IO.FS.createDirAll (dir / "elf")
  let out := dir / "elf" / name
  let lakeArgs ← lift "the request" (req.getObjValAs? (Array String) "linkArgs")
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
    let (file, member?) ← if line.endsWith ")" && !(← System.FilePath.pathExists line) then
        let parts := line.splitOn "("
        pure ("(".intercalate parts.dropLast, some ((parts.getLast!.dropEnd 1).toString))
      else pure (line, none)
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
  let tasks ← toAudit.mapM fun p => IO.asTask (auditToolchainInput p)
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
  let imageSha ← sha256File out
  -- The artifacts the reader read, which the replay must replay.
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
  let artHashes ← sha256Files (artFiles.map (·.2))
  let obj := Json.mkObj
  let record := obj [("schema", "verified_extern.c.image-1"), ("status", "image-checked"),
    ("level", "clang"), ("target", ← lift "the request" (req.getObjVal? "target")),
    ("toolchain", ← lift "the request" (req.getObjVal? "toolchain")),
    ("image", s!"elf/{name}"), ("sha256", imageSha),
    ("link", obj [("command", Lean.toJson cmd), ("arguments", Lean.toJson all),
      ("profile", Lean.toJson (profile.push "-Wl,--no-gc-sections"))]),
    ("inputs", Json.arr <| ((inputs.zip hashes).zip kinds).map fun ((p, h), k) =>
      obj [("path", p), ("sha256", h), ("kind", k),
        ("members", Lean.toJson (members.getD p #[]))]),
    ("units", Json.arr <| units.map fun (m, o, h, syms) =>
      obj [("module", m), ("object", o), ("sha256", h), ("symbols", Lean.toJson syms)]),
    ("callers", Json.arr <| callers.map fun (m, o, h, c) =>
      obj [("module", m), ("object", o), ("sha256", h), ("c", c)]),
    ("bindings", Json.arr (bindings.map (·.toJson))),
    ("inventory", obj [("path", invFile.toString), ("sha256", ← sha256File invFile)]),
    ("setup", obj [("path", setupFile.toString), ("sha256", ← sha256File setupFile)]),
    ("artifacts", Json.arr <| (artFiles.zip artHashes).map fun ((m, f), h) =>
      obj [("module", m), ("path", f), ("sha256", h)])]
  IO.FS.writeFile (dir / "image.json") (record.pretty ++ "\n")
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
