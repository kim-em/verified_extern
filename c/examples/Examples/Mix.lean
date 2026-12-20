/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! Phase 0's function, `(a + b) ^ (b << 3)`, in C (`mix.c`, which includes `mix_shift.h` by a
quoted include), bound to its Lean definition with the `lvcc` compiler (milestone 1b): the
`verified_extern.o` facet compiles the unit with the pinned `lean-cc` and checks its AST record.

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.Mix

def mix.prototype (a b : UInt64) : UInt64 := (a + b) ^^^ (b <<< 3)

noncomputable def unit := include_c "mix.c" using "c.json"

theorem mix.spec : LeanFFI.LeanCImplements [unit] "vx_mix"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64, .uint64], .uint64⟩ mix.prototype) := trivial

@[verified_extern (compiler := lvcc) mix.spec] def mix := mix.prototype

end Examples.Mix
