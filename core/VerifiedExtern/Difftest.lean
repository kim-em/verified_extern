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

/-- Edge value `k`, or `pick` if `k` is not an edge's index. -/
def Sample.pickAt {α} [Sample α] (k : Nat) (g : StdGen) : α × StdGen :=
  match (Sample.edges (α := α))[k]? with
  | some e => (e, g)
  | none => Sample.pick g

/-- A uniform draw of `bits` random bits. -/
def drawBits (bits : Nat) (g : StdGen) : Nat × StdGen := randNat g 0 (2 ^ bits - 1)

/-- Edge values of an unsigned type of `bits` bits, most important first (`Difftest.runAll` combines
a prefix): `0`, `1`, `2`, the maximum and its predecessor, the top bit and its neighbours (as signed:
the extremes), then every power of two and its neighbours; without repeats. -/
def unsignedEdges (bits : Nat) : Array Nat :=
  let top := 2 ^ (bits - 1)
  let es := #[0, 1, 2, 2 ^ bits - 1, 2 ^ bits - 2, top, top - 1, top + 1] ++
    ((List.range bits).toArray.flatMap fun k => #[2 ^ k, 2 ^ k - 1, 2 ^ k + 1])
  es.foldl (fun acc e => if e < 2 ^ bits && !acc.contains e then acc.push e else acc) #[]

instance sampleUInt8 : Sample UInt8 := ⟨(unsignedEdges 8).map (·.toUInt8), fun g => let (n, g) := drawBits 8 g; (n.toUInt8, g)⟩
instance sampleUInt16 : Sample UInt16 := ⟨(unsignedEdges 16).map (·.toUInt16), fun g => let (n, g) := drawBits 16 g; (n.toUInt16, g)⟩
instance sampleUInt32 : Sample UInt32 := ⟨(unsignedEdges 32).map (·.toUInt32), fun g => let (n, g) := drawBits 32 g; (n.toUInt32, g)⟩
instance sampleUInt64 : Sample UInt64 := ⟨(unsignedEdges 64).map (·.toUInt64), fun g => let (n, g) := drawBits 64 g; (n.toUInt64, g)⟩
instance sampleUSize : Sample USize := ⟨(unsignedEdges 64).map (·.toUSize), fun g => let (n, g) := drawBits 64 g; (n.toUSize, g)⟩
instance sampleInt8 : Sample Int8 := ⟨(unsignedEdges 8).map (·.toUInt8.toInt8), fun g => let (n, g) := drawBits 8 g; (n.toUInt8.toInt8, g)⟩
instance sampleInt16 : Sample Int16 := ⟨(unsignedEdges 16).map (·.toUInt16.toInt16), fun g => let (n, g) := drawBits 16 g; (n.toUInt16.toInt16, g)⟩
instance sampleInt32 : Sample Int32 := ⟨(unsignedEdges 32).map (·.toUInt32.toInt32), fun g => let (n, g) := drawBits 32 g; (n.toUInt32.toInt32, g)⟩
instance sampleInt64 : Sample Int64 := ⟨(unsignedEdges 64).map (·.toUInt64.toInt64), fun g => let (n, g) := drawBits 64 g; (n.toUInt64.toInt64, g)⟩
instance sampleISize : Sample ISize := ⟨(unsignedEdges 64).map (·.toUSize.toISize), fun g => let (n, g) := drawBits 64 g; (n.toUSize.toISize, g)⟩
instance sampleBool : Sample Bool := ⟨#[false, true], randBool⟩
instance sampleChar : Sample Char :=
  ⟨#['\x00', 'a', '\x7f'] ++ #[0x80, 0x7ff, 0x800, 0xd7ff, 0xe000, 0xffff, 0x10000, 0x10ffff].map Char.ofNat,
   fun g => let (n, g) := randNat g 0 0x10ffff; (Char.ofNat n, g)⟩
/-- Floats, with both signs of each: zero, the least and greatest subnormals, the least normal, one,
the greatest finite value, infinity and the canonical NaN; and random bit patterns. -/
def floatEdges : Array UInt64 :=
  let es : Array UInt64 := #[0x0, 0x1, 0x000fffffffffffff, 0x0010000000000000, 0x3ff0000000000000,
    0x7fefffffffffffff, 0x7ff0000000000000, 0x7ff8000000000000]
  es ++ es.map (· ||| 0x8000000000000000)
def float32Edges : Array UInt32 :=
  let es : Array UInt32 := #[0x0, 0x1, 0x007fffff, 0x00800000, 0x3f800000, 0x7f7fffff,
    0x7f800000, 0x7fc00000]
  es ++ es.map (· ||| 0x80000000)
instance sampleFloat : Sample Float :=
  ⟨floatEdges.map Float.ofBits,
   fun g => let (n, g) := drawBits 64 g; (Float.ofBits n.toUInt64, g)⟩
instance sampleFloat32 : Sample Float32 :=
  ⟨float32Edges.map Float32.ofBits,
   fun g => let (n, g) := drawBits 32 g; (Float32.ofBits n.toUInt32, g)⟩

/-- When two results agree. -/
class Same (α : Type) where
  same : α → α → Bool

/- Each scalar type's comparator, named so that the generated cases (`DifftestGen`) pass it
explicitly: the harness file's own instances (a local `BEq`, say) cannot replace it. -/
instance sameUInt8 : Same UInt8 := ⟨(· == ·)⟩
instance sameUInt16 : Same UInt16 := ⟨(· == ·)⟩
instance sameUInt32 : Same UInt32 := ⟨(· == ·)⟩
instance sameUInt64 : Same UInt64 := ⟨(· == ·)⟩
instance sameUSize : Same USize := ⟨(· == ·)⟩
instance sameInt8 : Same Int8 := ⟨(· == ·)⟩
instance sameInt16 : Same Int16 := ⟨(· == ·)⟩
instance sameInt32 : Same Int32 := ⟨(· == ·)⟩
instance sameInt64 : Same Int64 := ⟨(· == ·)⟩
instance sameISize : Same ISize := ⟨(· == ·)⟩
instance sameBool : Same Bool := ⟨(· == ·)⟩
instance sameChar : Same Char := ⟨(· == ·)⟩
instance sameFloat : Same Float := ⟨fun a b => (a.isNaN && b.isNaN) || a.toBits == b.toBits⟩
instance sameFloat32 : Same Float32 := ⟨fun a b => (a.isNaN && b.isNaN) || a.toBits == b.toBits⟩

/-- One binding's test: the number of edge values of each argument's type, and a call on
arguments drawn by `Sample.pickAt` from the given indices, with the disagreement it found, if any. -/
structure Case where
  name : String
  edgeCounts : Array Nat
  run : Array Nat → StdGen → Option String × StdGen

/-- The edge indices of the `i`th combination, in mixed radix over `counts`. -/
def combination (counts : Array Nat) (i : Nat) : Array Nat := Id.run do
  let mut i := i
  let mut ks := #[]
  for c in counts do
    ks := ks.push (i % c)
    i := i / c
  return ks

/-- How a value is reported: its `repr`, and for floats also its bits, which `repr` can hide. -/
class Shown (α : Type) where
  shown : α → String

instance (priority := low) {α} [Repr α] : Shown α := ⟨fun x => toString (repr x)⟩
instance : Shown Float := ⟨fun x => s!"{x} (bits 0x{String.ofList (Nat.toDigits 16 x.toBits.toNat)})"⟩
instance : Shown Float32 :=
  ⟨fun x => s!"{x} (bits 0x{String.ofList (Nat.toDigits 16 x.toBits.toNat)})"⟩

/-- The disagreement of one call, if the results differ. -/
def compare {β} [Same β] [Shown β] (args : List String) (got expected : β) : Option String :=
  if Same.same got expected then none
  else some s!"({", ".intercalate args}): the binding returned {Shown.shown got}, the \
    prototype {Shown.shown expected}"

/-- The largest `m` (at least 1, at most the largest count) for which the combinations of each
argument's first `m` edge values (or all of them, if fewer) number at most `budget`: the joint phase
runs those combinations. -/
def jointWidth (counts : Array Nat) (budget : Nat) : Nat := Id.run do
  let top := counts.foldl max 1
  let mut m := 1
  while m < top && (counts.map (min (m + 1))).foldl (· * ·) 1 ≤ budget do m := m + 1
  return m

/-- Run every case `n` times, from a fixed seed (so a failure is reproducible), and report: first on
every combination of each argument's first `jointWidth` edge values (at most `n / 2` calls), then
on drawn arguments. Exit status 0 if no case disagreed, 1 otherwise. -/
def runAll (cases : Array Case) (skipped : Array (String × String)) (n : Nat := 10000)
    (seed : Nat := 2026) : IO UInt32 := do
  for (name, why) in skipped do
    IO.println s!"verified_extern_difftest: {name}: skipped ({why})"
  let mut bad := 0
  for c in cases do
    let mut g := mkStdGen seed
    let mut found : Option String := none
    let m := jointWidth c.edgeCounts (n / 2)
    let limits := c.edgeCounts.map (min m)
    let joint := limits.foldl (· * ·) 1
    -- Out of range, so every argument is drawn.
    let drawn := c.edgeCounts
    for i in [0:n] do
      let (r, g') := c.run (if i < joint then combination limits i else drawn) g
      g := g'
      if let some d := r then found := some d; break
    match found with
    | some d => IO.eprintln s!"verified_extern_difftest: {c.name}: disagreement {d}"; bad := bad + 1
    | none =>
      let how := if limits == c.edgeCounts then s!"every combination of edge values ({joint})"
        else s!"every combination of each argument's first {m} edge values ({joint})"
      IO.println s!"verified_extern_difftest: {c.name}: {n} calls agree, {how} included"
  IO.println s!"verified_extern_difftest: {cases.size} bindings, {bad} with disagreements"
  return if bad == 0 then 0 else 1

end VerifiedExtern.Difftest
