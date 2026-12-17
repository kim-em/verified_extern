/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import DifftestFixtures.Wrong

/-! The difftest of the wrong binding, which must disagree (`scripts/difftest.sh`). -/

-- An equality under which the wrong result passes; the harness must not use it.
local instance : BEq UInt64 := ⟨fun _ _ => true⟩

-- A namesake of the harness's comparator, which must not capture it.
namespace Project
-- A numeral instance under which every generated index would be `2`, which `wrong` gets right.
local instance (priority := high) : OfNat Nat 0 := ⟨2⟩

@[instance_reducible] def VerifiedExtern.Difftest.sameUInt64 : _root_.VerifiedExtern.Difftest.Same UInt64 :=
  ⟨fun _ _ => true⟩

verified_extern_difftest_main
end Project
