/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL (scripts/c-backend.sh) when it is linked as a shared library: `CRejectLvccShared:shared`
and `Shared.LvccLib:dynlib` would export `vx_shared_lvcc`, whose visibility lean-cc cannot hide,
so the `verified_extern.o` facet refuses those fetches. The library itself builds. -/

namespace Shared.LvccLib

def f.prototype (x : UInt64) : UInt64 := x + 1

def unit := include_c "lvcc_lib.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_shared_lvcc" f.prototype := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end Shared.LvccLib
