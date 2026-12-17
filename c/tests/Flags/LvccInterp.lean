/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.Mix

/-! MUST FAIL the link (scripts/c-backend.sh): the root of `c_reject_lvcc_interp`, an executable
with `supportInterpreter`, which Lake links with `-rdynamic`, calling an `lvcc` binding: lean-cc
cannot give `vx_mix` hidden visibility, so the link would export it. -/

def main : IO UInt32 := do
  IO.println s!"{Examples.Mix.mix 1 2}"
  return 0
