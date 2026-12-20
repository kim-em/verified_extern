/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): `expect.c` calls `__builtin_expect` with a literal hint,
and a first argument with a comma in the middle operand of `?:`: the check finds the hint as the
call's last argument. -/

namespace Accept.Expect

def f.prototype (x : UInt64) : UInt64 := if x > 1 then x else 0

noncomputable def unit := include_c "expect.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_expect"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.Expect
