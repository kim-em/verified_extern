/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: a later module replaces a verified extern with a `@[csimp]` lemma used only
locally, which leaves no `@[csimp]` entry in the module. -/

namespace ReaderFixtures.LocalCSimp
def fast (a b : UInt64) : UInt64 := b + a
theorem add_eq_fast : @VerifiedExternTests.Accept.add = @fast := by
  funext a b
  simp [VerifiedExternTests.Accept.add, VerifiedExternTests.Accept.add.prototype, fast,
    UInt64.add_comm]
section
attribute [local csimp] add_eq_fast
def caller (a : UInt64) : UInt64 := VerifiedExternTests.Accept.add a 1
end
end ReaderFixtures.LocalCSimp
