/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `builtin_file.c` uses
`__builtin_FILE()`, whose value the preprocessed snapshot cannot keep. -/

namespace Reject.BuiltinFile

def f.prototype (x : UInt64) : UInt64 := x

def unit := include_c "builtin_file.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_builtin_file" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.BuiltinFile
