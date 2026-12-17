/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import DifftestFixtures.Wrong

/-! The difftest of the wrong binding, which must disagree (`scripts/difftest.sh`). -/

-- An equality under which the wrong result passes; the harness must not use it.
local instance : BEq UInt64 := ⟨fun _ _ => true⟩

verified_extern_difftest_main
