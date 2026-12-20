/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): with the root `outer` at `prefix_outer` and `inner` at
`prefix_outer/include`, the header `prefix_outer/include_extra/name.h`, found through `outer`, has
the name `outer/include_extra/name.h` for clang as for the frontend: the facet's prefix maps end at
a directory boundary, so `inner`'s does not match `include_extra`. -/

namespace Accept.PrefixSep

def f.prototype (x : UInt64) : UInt64 := x + 6

noncomputable def unit := include_c "prefix_sep.c" using "prefix.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_prefix_sep"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.PrefixSep
