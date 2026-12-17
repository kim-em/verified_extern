/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `alias.c` defines the bound
symbol as an alias (`__attribute__((alias))`) of a static function. -/

namespace Reject.Alias

def f.prototype (x : UInt64) : UInt64 := x

def unit : CFrontend.FrozenUnit := include_c "alias.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_alias" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Alias
