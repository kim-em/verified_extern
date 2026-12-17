/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the attribute (scripts/c-backend.sh): a borrowed `ByteArray` parameter; the C
backend takes scalar signatures only until milestones 2–4. -/

namespace Reject.NotScalar

def f.prototype (b : @& ByteArray) : UInt64 := b.size.toUInt64

def unit : CFrontend.FrozenUnit := include_c "scalar.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.NotScalar
