/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import Init.Data.Random

/-!
# The difftest's runtime (PLAN.md, *Difftest*)

The command `verified_extern_difftest_main` (`VerifiedExtern.DifftestGen`) generates one `Case`
per binding with a scalar signature. A case draws arguments, calls the binding (whose compiled
code calls the foreign symbol) and its prototype (compiled from its Lean definition), and compares
the results.

- **Inputs** (`Sample`): each argument is one of its type's edge values half of the time, and
  uniformly random otherwise.
- **Comparison** (`Same`): `==` for integers, `Bool` and `Char`. Floats are compared by their
  bits, except that any NaN equals any NaN: a C binding's spec permits any NaN payload.

Object arguments (milestones 2–4), the reference-count check, and the threaded harness come
later.
-/

public section

namespace VerifiedExtern.Difftest

/-- Edge values and a uniform draw. -/
class Sample (α : Type) where
  edges : Array α
  draw : StdGen → α × StdGen

/-- An edge value half of the time, a uniform draw otherwise. -/
def Sample.pick {α} [Sample α] (g : StdGen) : α × StdGen :=
  let (b, g) := randBool g
  let es := Sample.edges (α := α)
  if b then
    let (i, g) := randNat g 0 (es.size - 1)
    match es[i]? with
    | some e => (e, g)
    | none => Sample.draw g
  else Sample.draw g

/-- A uniform draw of `bits` random bits. -/
def drawBits (bits : Nat) (g : StdGen) : Nat × StdGen := randNat g 0 (2 ^ bits - 1)

/-- Edge values of an unsigned type of `bits` bits: `0`, `1`, powers of two and their
neighbours, and the maximum. -/
def unsignedEdges (bits : Nat) : Array Nat :=
  #[0, 1, 2, 2 ^ bits - 1, 2 ^ bits - 2] ++
    ((List.range bits).toArray.flatMap fun k => #[2 ^ k, 2 ^ k - 1, 2 ^ k + 1])
    |>.filter (· < 2 ^ bits)

instance : Sample UInt8 := ⟨(unsignedEdges 8).map (·.toUInt8), fun g => let (n, g) := drawBits 8 g; (n.toUInt8, g)⟩
instance : Sample UInt16 := ⟨(unsignedEdges 16).map (·.toUInt16), fun g => let (n, g) := drawBits 16 g; (n.toUInt16, g)⟩
instance : Sample UInt32 := ⟨(unsignedEdges 32).map (·.toUInt32), fun g => let (n, g) := drawBits 32 g; (n.toUInt32, g)⟩
instance : Sample UInt64 := ⟨(unsignedEdges 64).map (·.toUInt64), fun g => let (n, g) := drawBits 64 g; (n.toUInt64, g)⟩
instance : Sample USize := ⟨(unsignedEdges 64).map (·.toUSize), fun g => let (n, g) := drawBits 64 g; (n.toUSize, g)⟩
instance : Sample Int8 := ⟨(unsignedEdges 8).map (·.toUInt8.toInt8), fun g => let (n, g) := drawBits 8 g; (n.toUInt8.toInt8, g)⟩
instance : Sample Int16 := ⟨(unsignedEdges 16).map (·.toUInt16.toInt16), fun g => let (n, g) := drawBits 16 g; (n.toUInt16.toInt16, g)⟩
instance : Sample Int32 := ⟨(unsignedEdges 32).map (·.toUInt32.toInt32), fun g => let (n, g) := drawBits 32 g; (n.toUInt32.toInt32, g)⟩
instance : Sample Int64 := ⟨(unsignedEdges 64).map (·.toUInt64.toInt64), fun g => let (n, g) := drawBits 64 g; (n.toUInt64.toInt64, g)⟩
instance : Sample ISize := ⟨(unsignedEdges 64).map (·.toUSize.toISize), fun g => let (n, g) := drawBits 64 g; (n.toUSize.toISize, g)⟩
instance : Sample Bool := ⟨#[false, true], randBool⟩
instance : Sample Char :=
  ⟨#['\x00', 'a', '\x7f'] ++ #[0x80, 0x7ff, 0x800, 0xd7ff, 0xe000, 0xffff, 0x10000, 0x10ffff].map Char.ofNat,
   fun g => let (n, g) := randNat g 0 0x10ffff; (Char.ofNat n, g)⟩
/-- Floats: signed zeros, infinities, a NaN, the extremes and subnormals, and random bit
patterns (every encoding, NaNs included). -/
instance : Sample Float :=
  ⟨#[0x0, 0x8000000000000000, 0x7ff0000000000000, 0xfff0000000000000, 0x7ff8000000000000,
     0x3ff0000000000000, 0x0000000000000001, 0x000fffffffffffff, 0x7fefffffffffffff].map
     Float.ofBits,
   fun g => let (n, g) := drawBits 64 g; (Float.ofBits n.toUInt64, g)⟩
instance : Sample Float32 :=
  ⟨#[0x0, 0x80000000, 0x7f800000, 0xff800000, 0x7fc00000, 0x3f800000, 0x00000001, 0x007fffff,
     0x7f7fffff].map Float32.ofBits,
   fun g => let (n, g) := drawBits 32 g; (Float32.ofBits n.toUInt32, g)⟩

/-- When two results agree. -/
class Same (α : Type) where
  same : α → α → Bool

instance (priority := low) {α} [BEq α] : Same α := ⟨(· == ·)⟩
instance : Same Float := ⟨fun a b => (a.isNaN && b.isNaN) || a.toBits == b.toBits⟩
instance : Same Float32 := ⟨fun a b => (a.isNaN && b.isNaN) || a.toBits == b.toBits⟩

/-- One binding's test: a draw of its arguments, and the disagreement it found, if any. -/
structure Case where
  name : String
  run : StdGen → Option String × StdGen

/-- The disagreement of one call, if the results differ. -/
def compare {β} [Same β] [Repr β] (args : List String) (got expected : β) : Option String :=
  if Same.same got expected then none
  else some s!"({", ".intercalate args}): the binding returned {repr got}, the prototype \
    {repr expected}"

/-- Run every case `n` times, from a fixed seed (so a failure is reproducible), and report.
Exit status 0 if no case disagreed, 1 otherwise. -/
def runAll (cases : Array Case) (skipped : Array (String × String)) (n : Nat := 10000)
    (seed : Nat := 2026) : IO UInt32 := do
  for (name, why) in skipped do
    IO.println s!"verified_extern_difftest: {name}: skipped ({why})"
  let mut bad := 0
  for c in cases do
    let mut g := mkStdGen seed
    let mut found : Option String := none
    for _ in [0:n] do
      let (r, g') := c.run g
      g := g'
      if let some d := r then found := some d; break
    match found with
    | some d => IO.eprintln s!"verified_extern_difftest: {c.name}: disagreement {d}"; bad := bad + 1
    | none => IO.println s!"verified_extern_difftest: {c.name}: {n} calls agree"
  IO.println s!"verified_extern_difftest: {cases.size} bindings, {bad} with disagreements"
  return if bad == 0 then 0 else 1

end VerifiedExtern.Difftest
