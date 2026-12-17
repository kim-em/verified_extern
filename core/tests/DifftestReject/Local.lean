/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.TestBackend

/-! Must fail (`scripts/difftest.sh`): the binding is declared in the harness file, where an
attribute after the command could still redirect its calls or its prototype's. -/

open VerifiedExternTests

def here.prototype (a : UInt64) : UInt64 := a
theorem here.spec : TestImpl "vx_here" "scalar" "scalar" here.prototype := trivial
@[verified_extern here.spec] def here := here.prototype

verified_extern_difftest_main
