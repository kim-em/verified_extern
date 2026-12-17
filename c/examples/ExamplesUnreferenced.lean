/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.Xorshift

/-! Imports `Examples.Xorshift` and never calls it: Lake's own link, with `--gc-sections`, may drop
the unit's code, but the image check's link keeps every verified section (`--no-gc-sections` last),
which scripts/c-image.sh checks. -/

def main : IO UInt32 := do
  IO.println "c_examples_unreferenced: ok"
  return 0
