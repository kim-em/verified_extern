/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the attribute (scripts/c-backend.sh): the `lvcc` level is milestone 8. -/

namespace Reject.Lvcc

def f.prototype (x : UInt64) : UInt64 := x

def unit : CFrontend.FrozenUnit := include_c "scalar.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar" f.prototype := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end Reject.Lvcc
