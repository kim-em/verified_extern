/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the unit's own header
`pragma_once.h` has `#pragma once`, inert for both compilers, but a unit and its own headers may
have no pragma at all (the source scan, `lexProblem?`; `lean.h`'s, in `Accept.LeanHeader`, are the
toolchain's). -/

namespace Reject.PragmaOnce

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "pragma_once.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_pragma_once"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.PragmaOnce
