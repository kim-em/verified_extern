/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `warning.c` has a `#warning`,
which the warning policy (`-Werror`) makes an error while preprocessing. -/

namespace Reject.Warning

def f.prototype (x : UInt64) : UInt64 := x

def unit := include_c "warning.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_warning" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Warning
