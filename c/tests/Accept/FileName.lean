/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST BUILD (scripts/c-backend.sh): `file_name.c` checks that `__FILE__` and `__BASE_FILE__`
are its own name, as when it is compiled in its own directory. -/

namespace Accept.FileName

def f.prototype (x : UInt64) : UInt64 := x + 1

def unit := include_c "file_name.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_file_name" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.FileName
