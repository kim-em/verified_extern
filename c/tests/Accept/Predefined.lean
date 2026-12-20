/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): `predefined.c` branches on macros that clang predefines at
the facet's flags (`__OPTIMIZE__` at `-O2`, `__PIC__` at `-fPIC`, `__clang__`) and lean-c-frontend
does not: the facet preprocesses with the frontend's predefined macros (`-undef`, then its own), so
clang takes the branch the frontend took. -/

namespace Accept.Predefined

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "predefined.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_predefined"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.Predefined
