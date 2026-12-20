/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): `file_name.c` checks that `__FILE__` and `__BASE_FILE__`
are its logical name in the manifest's source root, `src/file_name.c`, for clang as for the
frontend. -/

namespace Accept.FileName

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "file_name.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_file_name"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.FileName
