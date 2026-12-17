/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/

/-! Semantic-audit fixture (`scripts/AxiomAudit.lean`): with the generation turned off, a
hand-written `T.ctorIdx` implemented by a hand-written `T.ctorIdx._impl`, which the audit must
not take for Lean's own. -/

namespace ReaderFixtures.FakeCtorIdx
set_option genCtorIdx false in
inductive Two | a | b

unsafe def Two.ctorIdx._impl (_ : Two) : Nat := 7

@[implemented_by Two.ctorIdx._impl] def Two.ctorIdx : Two → Nat
  | .a => 1
  | .b => 0

-- The generated shape, but matching on a fixed constructor, not on the argument.
set_option genCtorIdx false in
inductive Three | a | b | c

unsafe def Three.ctorIdx._impl (x : Three) : Nat := getObjTagNat x

@[implemented_by Three.ctorIdx._impl] def Three.ctorIdx : Three → Nat :=
  fun _ => Three.casesOn (motive := fun _ => Nat) Three.b 0 1 2
end ReaderFixtures.FakeCtorIdx
