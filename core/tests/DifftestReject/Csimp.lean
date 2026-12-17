/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import DifftestFixtures.Wrong

/-! Must fail (`scripts/difftest.sh`): a local `@[csimp]` lemma replaces the wrong binding by its
prototype, so a difftest here would compare the prototype with itself and pass. -/

theorem wrong_eq : @DifftestFixtures.Wrong.wrong = @DifftestFixtures.Wrong.wrong.prototype := rfl
attribute [local csimp] wrong_eq

verified_extern_difftest_main
