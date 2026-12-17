/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import DifftestFixtures.Wrong

/-! Must fail (`scripts/difftest.sh`): a local `@[csimp]` lemma replaces the wrong binding's
prototype by the binding, so a difftest here would compare the symbol with itself and pass. -/

theorem proto_eq : @DifftestFixtures.Wrong.wrong.prototype = @DifftestFixtures.Wrong.wrong := rfl
attribute [local csimp] proto_eq

verified_extern_difftest_main
