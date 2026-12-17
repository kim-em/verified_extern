/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.TestBackend

/-! A binding whose C implementation (`vx_wrong` in `tests/difftest/impls.c`) is wrong at `1`:
the difftest must report it (`scripts/difftest.sh`). Its statement is the test backend's `True`. -/

open VerifiedExternTests

namespace DifftestFixtures.Wrong
def wrong.prototype (a : UInt64) : UInt64 := a * 3
theorem wrong.spec : TestImpl "vx_wrong" "scalar" "scalar" wrong.prototype := trivial
@[verified_extern wrong.spec] def wrong := wrong.prototype
end DifftestFixtures.Wrong
