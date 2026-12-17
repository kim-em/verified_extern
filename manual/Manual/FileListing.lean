/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VersoManual

/-! # File cards

Ported from `asm_extern`'s manual (`manual/Manual/FileListing.lean`), the C variant only.

`` ```cFile "c/examples/Examples/fnv1a.c" (name := "fnv1a.c") `` shows a C file of the repository as a
shaded box with the file's name on a tab above it, linked to the file on GitHub. The block's
contents must be the file's: if they differ, the build fails and shows the file, so the manual
cannot drift from it.

The file must be an input of the `Manual` library (`requireInput`): an `input_file` of
`manual/lakefile.lean` that the library lists in `needs`, so that a change to the file rebuilds
the chapters that show it. -/

open Lean
open Verso Doc Elab ArgParse Output Html
open Verso.Genre.Manual

namespace Manual.FileListing

/-- The repository on GitHub. -/
def repoUrl : String := "https://github.com/kim-em/verified_extern"

/-- The branch the tabs link to. -/
def repoRef : String := "main"

/-! ## The box -/

/-- The style sheet, added once to every page. Like `chat`'s, it follows the page's
`color-scheme`. -/
def css : String := r#"
.file-listing {
  --file-listing-bg: #f6f6f8;
  --file-listing-bg: light-dark(#f6f6f8, #202025);
  --file-listing-border: #d4d4da;
  --file-listing-border: light-dark(#d4d4da, #4a4a52);
  --file-listing-tab-fg: #4b4b52;
  --file-listing-tab-fg: light-dark(#4b4b52, #c2c2c8);
  margin: var(--verso--box-vertical-margin, 1.5rem) 0;
}
.file-listing > .file-tab {
  display: inline-block;
  position: relative;
  z-index: 1;
  margin-bottom: -1px;
  padding: 0.15rem 0.75rem;
  background: var(--file-listing-bg);
  border: 1px solid var(--file-listing-border);
  border-bottom: 1px solid var(--file-listing-bg);
  border-radius: 0.3rem 0.3rem 0 0;
  font-family: var(--verso-code-font-family);
  font-size: 0.85rem;
  color: var(--file-listing-tab-fg);
}
.file-listing > .file-tab a {
  color: inherit;
  text-decoration: none;
}
.file-listing > .file-tab a:hover {
  text-decoration: underline;
}
.file-listing > .file-body {
  background: var(--file-listing-bg);
  border: 1px solid var(--file-listing-border);
  border-radius: 0 0.3rem 0.3rem 0.3rem;
  padding: 0.6rem 0.9rem;
  overflow-x: auto;
}
.file-listing > .file-body > pre {
  margin: 0;
}
"#

-- A file's listing: the name on a tab (a link to `url`, if given) above the contents.
block_extension Block.fileListing (name : String) (url : Option String) where
  data := Json.arr #[.str name, toJson url]
  traverse _ _ _ := pure none
  toTeX := none
  extraCss := [css]
  toHtml :=
    open Verso.Output.Html in
    some fun _ goB _ data blocks => do
      let .arr #[.str fileName, urlJson] := data
        | Verso.reportError s!"fileListing: malformed data {data.compress}"; pure .empty
      let url : Option String := (fromJson? urlJson).toOption.join
      let label : Html := match url with
        | some u => html%{<a href={u}>{fileName}</a>}
        | none => .text fileName
      pure html%{
        <div class="file-listing">
          <div class="file-tab">{label}</div>
          <div class="file-body">{← blocks.mapM goB}</div>
        </div>
      }

/-! ## The block -/

/-- The arguments of `cFile`: the path of the file in the repository, and the name shown. -/
structure CFileConfig where
  path : String
  name : String

instance : FromArgs CFileConfig DocElabM where
  fromArgs := CFileConfig.mk <$> .positional `path .string <*> .named `name .string false

/-- The root of the repository: the nearest directory above the current file that has
`manual/lakefile.lean`. -/
def repoRoot : DocElabM System.FilePath := do
  let file ← IO.FS.realPath (← getFileName)
  let mut dir := file.parent
  for _ in [0:64] do
    let some d := dir | break
    if ← (d / "manual" / "lakefile.lean").pathExists then return d
    dir := d.parent
  throwError "manual: no repository root (a directory with `manual/lakefile.lean`) above {file}"

/-- The files that `manual/lakefile.lean` makes inputs of the `Manual` library, as real paths:
the `path` of each `input_file` declaration whose name is in the `needs` of `lean_lib Manual`.
The lakefile is read as text: `input_file NAME where` and `lean_lib Manual where` each start a
declaration whose fields are the indented lines after it. -/
def declaredInputs (root : System.FilePath) : IO (Array System.FilePath) := do
  let lakefile := root / "manual" / "lakefile.lean"
  let lines := (← IO.FS.readFile lakefile).splitOn "\n"
  -- The declaration that the current line belongs to.
  let mut decl : Option (String × String) := none
  let mut paths : Array (String × String) := #[]
  let mut needs := ""
  let mut inNeeds := false
  for l in lines do
    let t := l.trimAscii.copy
    if !l.startsWith " " && !t.isEmpty then
      inNeeds := false
      decl := match t.splitOn " " with
        | [kind, nm, "where"] => some (kind, nm)
        | _ => none
    else if let some (kind, nm) := decl then
      if kind == "input_file" && t.startsWith "path := \"" then
        paths := paths.push (nm, ((t.drop 9).dropEnd 1).copy)
      if kind == "lean_lib" && nm == "Manual" && t.startsWith "needs := #[" then
        inNeeds := true
      if inNeeds then
        needs := needs ++ " " ++ t
        if t.endsWith "]" then inNeeds := false
  let names := ((needs.replace "needs := #[" "").replace "]" "").splitOn ","
    |>.map (·.trimAscii.copy)
  let mut out := #[]
  for (nm, path) in paths do
    if names.contains nm then
      let file := root / "manual" / path
      if ← file.pathExists then out := out.push (← IO.FS.realPath file)
  return out

/-- Fails unless `path`, relative to the root of the repository, is an input of the `Manual`
library (`declaredInputs`). `who` names the block, for the error. -/
def requireInput (who : String) (root : System.FilePath) (path : String) : DocElabM Unit := do
  let file := root / path
  unless ← file.pathExists do throwError "{who}: {file} does not exist"
  unless (← declaredInputs root).contains (← IO.FS.realPath file) do
    let rel := if path.startsWith "manual/" then (path.drop 7).copy else "../" ++ path
    throwError "{who}: {path} is not an input of the manual's library, so Lake would not \
      rebuild this chapter when it changes. Declare it in manual/lakefile.lean with \
      `input_file NAME where path := \"{rel}\"` and add NAME to the \
      `needs` of `lean_lib Manual`."

/-- Shows a C file of the repository; see the module documentation. -/
@[code_block]
def cFile : CodeBlockExpanderOf CFileConfig
  | cfg, str => do
    let path : System.FilePath := cfg.path
    if path.isAbsolute || path.components.contains ".." then
      throwError "cFile: expected a path inside the repository, got {cfg.path}"
    let root ← repoRoot
    requireInput "cFile" root cfg.path
    let contents ← IO.FS.readFile (root / path)
    let code := str.getVersoCodeBlock
    unless contents.trimAsciiEnd == code.trimAsciiEnd do
      throwErrorAt str "cFile: the block differs from {cfg.path}, which is:\n{contents}"
    let url := s!"{repoUrl}/blob/{repoRef}/{cfg.path}"
    ``(Verso.Doc.Block.other (Block.fileListing $(quote cfg.name) (some $(quote url)))
        #[Verso.Doc.Block.code $(quote code)])

end Manual.FileListing
