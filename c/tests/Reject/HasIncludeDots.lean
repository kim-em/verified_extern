/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `has_include_dots.c` asks
`__has_include` for `no_such_dir/../stddef.h`, which lean-c-frontend resolves in its logical
roots, normalizing the name, while clang looks for the directory `no_such_dir`: the facet refuses a
name that is not a plain relative path. -/

namespace Reject.HasIncludeDots

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "has_include_dots.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_has_include_dots"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.HasIncludeDots
