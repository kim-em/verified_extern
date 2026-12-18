/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.SipHash
import Examples.Fnv1a

/-! Known answers, from implementations independent of this repository:
- FNV-1a (64-bit) of eight zero bytes: `0xa8c7f832281a39c5`;
- SipHash-1-3 under the zero key, of the bytes `00 01 … 07` and of eight zero bytes:
  `0xead411e67ebe2eea` and `0xbd60acb658c79e45`. Both CPython 3.12's `hash` of those `bytes` with
  `PYTHONHASHSEED=0` (its algorithm is `siphash13`, and seed `0` zeroes its key) and Rust's
  `DefaultHasher::new()` (SipHash-1-3, key `(0, 0)`) after one `write` of the bytes give them.

Each call below runs the C object (the prototype is the Lean definition, not called here). -/

def main : IO UInt32 := do
  let f := Examples.Fnv1a.fnv1a 0
  let s1 := Examples.SipHash.siphash13 0 0 0x0706050403020100
  let s2 := Examples.SipHash.siphash13 0 0 0
  IO.println s!"fnv1a(0) = {f}, siphash13(0, 0, 0x0706050403020100) = {s1}, \
    siphash13(0, 0, 0) = {s2}"
  let ok := f == 0xa8c7f832281a39c5 && s1 == 0xead411e67ebe2eea && s2 == 0xbd60acb658c79e45
  unless ok do IO.eprintln "c_examples_demo: a known answer differs"
  return if ok then 0 else 1
