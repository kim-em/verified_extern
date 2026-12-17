/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Phase0.Mix

/-- Calls `vx_mix` through `Phase0.mix`, and compares with the prototype. -/
def main : IO UInt32 := do
  let cases : List (UInt64 × UInt64) :=
    [(3, 5), (0, 0), (0xffffffffffffffff, 1), (0x0123456789abcdef, 0xfedcba9876543210)]
  let mut bad := 0
  for (a, b) in cases do
    let got := Phase0.mix a b
    let want := (a + b) ^^^ (b <<< 3)
    IO.println s!"mix {a} {b} = {got}"
    if got != want then
      IO.eprintln s!"  expected {want}"
      bad := bad + 1
  return if bad == 0 then 0 else 1
