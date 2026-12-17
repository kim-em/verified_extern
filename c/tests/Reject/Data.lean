/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `data.c` defines the bound
symbol as a data object (renamed by an assembler label), not a function. -/

namespace Reject.Data

def f.prototype (x : UInt64) : UInt64 := x

def unit : CFrontend.FrozenUnit := include_c "data.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_data" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Data
