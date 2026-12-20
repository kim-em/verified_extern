/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL (scripts/c-backend.sh) in an archive or a shared library: `CRejectLvccShared:static`,
`:static.export` and `:shared`, and `Shared.LvccLib:dynlib`, would take `vx_shared_lvcc`, whose
visibility lean-cc cannot hide, so the `verified_extern.o` facet refuses those fetches. The
module's own facet, and the library's Lean build, succeed. -/

namespace Shared.LvccLib

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "lvcc_lib.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_shared_lvcc"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end Shared.LvccLib
