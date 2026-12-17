/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `extra_global.c` also defines
the non-static `reject_extra_helper`, an entry into the unit that is not a verified symbol. -/

namespace Reject.ExtraGlobal

def f.prototype (x : UInt64) : UInt64 := x * 3

def unit : CFrontend.FrozenUnit := include_c "extra_global.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_extra_global" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.ExtraGlobal
