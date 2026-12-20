/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): `attr_args.c` passes an enum constant named `alias` as an
attribute argument (`aligned(alias)`); the source scan refuses attribute names only. -/

namespace Accept.AttrArgs

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "attr_args.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_attr_args"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.AttrArgs
