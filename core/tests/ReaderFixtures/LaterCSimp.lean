/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: a later module replaces the prototype of a verified extern with `@[csimp]`. -/

namespace ReaderFixtures.LaterCSimp
def fast (a b : UInt64) : UInt64 := b + a
@[csimp] theorem add_eq_fast : @VerifiedExternTests.Accept.add.prototype = @fast := by
  funext a b; simp [VerifiedExternTests.Accept.add.prototype, fast, UInt64.add_comm]
end ReaderFixtures.LaterCSimp
