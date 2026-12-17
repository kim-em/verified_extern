/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Missing.Binding

/-! MUST FAIL (scripts/c-image.sh): the root of `c_missing_facet`, which calls a binding of a
library without the `verified_extern.o` facet. -/

def main : IO UInt32 := do
  IO.println s!"{Missing.Binding.quadruple 3}"
  return 0
