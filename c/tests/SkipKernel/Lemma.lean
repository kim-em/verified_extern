/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lean.AddDecl

/-! MUST FAIL the replay (scripts/c-image.sh): a theorem of `False`, added with kernel checking off
(`debug.skipKernelTC`), so its `.olean` holds a proof the kernel never checked, and would refuse. -/

open Lean in
set_option debug.skipKernelTC true in
run_meta do
  let val : TheoremVal :=
    { name := `SkipKernel.bogus, levelParams := [], type := mkConst ``False,
      value := mkConst ``True.intro }
  addDecl (.thmDecl val)
