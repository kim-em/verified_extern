/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

/-! A root under the module system whose code generation Lake postpones (`compiler.postponeCompile`,
set by its executable in `c/lakefile.lean`): Lake writes its IR and C file with `leanir`, and the
image check must do the same when it elaborates the module again (scripts/c-image.sh). -/

public def main : IO UInt32 := do
  IO.println "c_examples_postponed: ok"
  return 0
