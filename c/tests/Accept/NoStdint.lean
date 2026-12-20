/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): the unit's manifest, `nostdint.json`, has no root with
`<stdint.h>` (only the source root and the frontend's), and the unit uses `unsigned long`: the
facet's declarations of the bound symbols (`uint64_t`) are preprocessed with no header, their
types being clang's own predefined type macros, whatever the unit's manifest gives. -/

namespace Accept.NoStdint

def f.prototype (x : UInt64) : UInt64 := x + 7

noncomputable def unit := include_c "no_stdint.c" using "nostdint.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_no_stdint"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.NoStdint
