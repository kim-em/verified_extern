/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST BUILD (scripts/c-backend.sh): an `lvcc` unit in a file whose name is 254 bytes long, which
lean-cc's driver could not compile under that name (its intermediate `0-<stem>.s` would exceed a
path component); the facet stages it under a bounded name. -/

namespace Accept.LvccLong254

def f.prototype (x : UInt64) : UInt64 := x + 254

def unit := include_c "llllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllll.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_lvcc_long254" f.prototype := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end Accept.LvccLong254
