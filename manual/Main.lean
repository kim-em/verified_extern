/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VersoManual
import Manual

open Verso.Genre.Manual

/-- `lake exe manual` writes the multi-page HTML manual to `_out/html-multi`. -/
def config : Config where
  emitTeX := false
  emitHtmlSingle := .no
  emitHtmlMulti := .immediately
  htmlDepth := 1
  sourceLink := some "https://github.com/kim-em/verified_extern"
  issueLink := some "https://github.com/kim-em/verified_extern/issues"

def main := manualMain (%doc Manual) (config := { config with })
