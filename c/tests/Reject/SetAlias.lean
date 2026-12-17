/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `set_alias.c` gives the bound
symbol a second name with an assembler `.set`. -/

namespace Reject.SetAlias

def f.prototype (x : UInt64) : UInt64 := x

def unit : CFrontend.FrozenUnit := include_c "set_alias.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_set_alias" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SetAlias
