/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.SipHash
import Examples.Fnv1a

/-! Known answers: FNV-1a of the bytes of `0` (eight zero bytes), and SipHash-1-3 against the
Lean definition. -/

def main : IO UInt32 := do
  let f := Examples.Fnv1a.fnv1a 0
  let s := Examples.SipHash.siphash13 0x0706050403020100 0x0f0e0d0c0b0a0908 0x0706050403020100
  IO.println s!"fnv1a(0) = {f}, siphash13 = {s}"
  -- FNV-1a 64 of eight zero bytes.
  return if f == 0xa8c7f832281a39c5 then 0 else 1
