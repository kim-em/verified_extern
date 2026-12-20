/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): an `lvcc` unit in the file `@lvcc_at.c`, which lean-cc
would read as a response file if it were given the bare name (the facet passes `./@lvcc_at.c`),
calling `__builtin_popcountl` and `__builtin_bswap64`, two of the builtins an `lvcc` unit may
call (`lvccBuiltins`). -/

namespace Accept.LvccAt

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "@lvcc_at.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_lvcc_at"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end Accept.LvccAt
