/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.Fnv1a

/-! MUST FAIL the image check (scripts/c-image.sh): the root of `c_reject_link_args`, whose
`moreLinkArgs` wrap the verified symbol (`-Wl,--wrap=vx_fnv1a_word`), which would send every call
to `__wrap_vx_fnv1a_word` while the image still defines `vx_fnv1a_word`. -/

def main : IO UInt32 := do
  IO.println s!"{Examples.Fnv1a.fnv1a 0}"
  return 0
