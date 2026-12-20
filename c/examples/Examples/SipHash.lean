/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! SipHash-1-3 of one word, in C (`siphash13.c`), bound to its Lean definition.

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.SipHash

def rotl (x : UInt64) (b : UInt64) : UInt64 := (x <<< b) ||| (x >>> (64 - b))

structure State where
  v0 : UInt64
  v1 : UInt64
  v2 : UInt64
  v3 : UInt64

def round (s : State) : State :=
  let v0 := s.v0 + s.v1; let v1 := rotl s.v1 13; let v1 := v1 ^^^ v0; let v0 := rotl v0 32
  let v2 := s.v2 + s.v3; let v3 := rotl s.v3 16; let v3 := v3 ^^^ v2
  let v0 := v0 + v3; let v3 := rotl v3 21; let v3 := v3 ^^^ v0
  let v2 := v2 + v1; let v1 := rotl v1 17; let v1 := v1 ^^^ v2; let v2 := rotl v2 32
  ⟨v0, v1, v2, v3⟩

def absorb (s : State) (m : UInt64) : State :=
  let s := round { s with v3 := s.v3 ^^^ m }
  { s with v0 := s.v0 ^^^ m }

def siphash13.prototype (k0 k1 m : UInt64) : UInt64 :=
  let s : State := ⟨k0 ^^^ 0x736f6d6570736575, k1 ^^^ 0x646f72616e646f6d,
    k0 ^^^ 0x6c7967656e657261, k1 ^^^ 0x7465646279746573⟩
  let s := absorb (absorb s m) ((8 : UInt64) <<< 56)
  let s := round (round (round { s with v2 := s.v2 ^^^ 0xff }))
  s.v0 ^^^ s.v1 ^^^ s.v2 ^^^ s.v3

noncomputable def unit := include_c "siphash13.c" using "c.json"

theorem siphash13.spec : LeanFFI.LeanCImplements [unit] "vx_siphash13"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64, .uint64, .uint64], .uint64⟩ siphash13.prototype) :=
  trivial

@[verified_extern siphash13.spec] def siphash13 := siphash13.prototype

end Examples.SipHash
