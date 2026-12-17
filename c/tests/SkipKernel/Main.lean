/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import SkipKernel.Binding

/-! The root of `c_skip_kernel`, which must pass the image check and fail the replay
(scripts/c-image.sh). -/

def main : IO UInt32 := do
  return if SkipKernel.Binding.triple 2 == 6 then 0 else 1
