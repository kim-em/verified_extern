/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: a local `@[csimp]` replacement whose proof is a `def`, which `@[csimp]` accepts
as it checks only the type. -/

namespace ReaderFixtures.LocalCSimpDef
def fast (a b : UInt64) : UInt64 := b + a
set_option linter.defProp false in
def add_eq_fast : @VerifiedExternTests.Accept.add = @fast := by
  funext a b
  simp [VerifiedExternTests.Accept.add, VerifiedExternTests.Accept.add.prototype, fast,
    UInt64.add_comm]
section
attribute [local csimp] add_eq_fast
def caller (a : UInt64) : UInt64 := VerifiedExternTests.Accept.add a 1
end
end ReaderFixtures.LocalCSimpDef
