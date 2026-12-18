/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.Mix

/-! MUST FAIL the link (scripts/c-backend.sh): the root of `c_reject_lvcc_link_libs`, an executable
that links a shared library (`moreLinkLibs`), calling an `lvcc` binding. -/

def main : IO UInt32 := do
  IO.println s!"{Examples.Mix.mix 1 2}"
  return 0
