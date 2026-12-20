/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): an `lvcc` unit in a file whose name is 250 bytes long (the longest a unit can have: its
expected record, `c.records/<name>.json`, has a 255-byte name). The facet stages a name of more
than 128 bytes under its digest: lean-cc's driver writes `0-<stem>.s` beside the file it compiles,
which would exceed a path component for a name of more than 251 bytes. -/

namespace Accept.LvccLong250

def f.prototype (x : UInt64) : UInt64 := x + 250

noncomputable def unit := include_c "llllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllllll.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_lvcc_long250"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end Accept.LvccLong250
