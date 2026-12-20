/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `fenv.c` has
`#pragma STDC FENV_ACCESS ON`, which marks the floating-point operations of lean-c-frontend's AST as
sensitive to the floating-point environment, while clang compiles them as it likes. No pragma
reaches either compiler but the inert ones of the toolchain's headers. -/

namespace Reject.Fenv

def f.prototype (x : UInt64) : UInt64 := x &&& 0xffff

noncomputable def unit := include_c "fenv.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_fenv"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Fenv
