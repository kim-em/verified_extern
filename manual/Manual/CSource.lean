/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VersoManual

/-! # The `cSource` code block

`` ```cSource "double.c" `` shows a C file, relative to the chapter's directory (as `include_c`
reads it), as a plain code block. The block's contents must be the file's: if they differ, the
build fails and shows the file, so the page cannot drift from the unit the chapter freezes. -/

open Lean Verso Doc Elab ArgParse

namespace Manual.CSource

/-- The arguments of `cSource`: the file, relative to the chapter's directory. -/
structure CSourceConfig where
  path : String

instance : FromArgs CSourceConfig DocElabM where
  fromArgs := CSourceConfig.mk <$> .positional `path .string

/-- Shows a C file next to the chapter; see the module documentation. -/
@[code_block]
def cSource : CodeBlockExpanderOf CSourceConfig := fun cfg str => do
  let file : System.FilePath := ← getFileName
  let dir : System.FilePath := file.parent.getD "."
  let contents ← IO.FS.readFile (dir / cfg.path)
  let code := str.getVersoCodeBlock
  unless contents.trimAsciiEnd == code.trimAsciiEnd do
    throwErrorAt str "cSource: the block differs from {cfg.path}, which is:\n{contents}"
  ``(Verso.Doc.Block.code $(quote code))

end Manual.CSource
