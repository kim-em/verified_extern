/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `constructor.c` has a `static`
constructor, which the loader runs before any verified call. -/

namespace Reject.Constructor

def f.prototype (x : UInt64) : UInt64 := x

def unit := include_c "constructor.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_constructor" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Constructor
