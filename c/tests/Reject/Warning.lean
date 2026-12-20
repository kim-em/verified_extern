/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `warning.c` has a `#warning`.
The units check refuses it first, as a warning of lean-c-frontend's preprocessing (the frontend
writes the record of a run that warns); clang's warning policy (`-Werror`) would make it an error
too. `Reject.SysWarning` is the case clang does not see, a `#warning` in a system root's header. -/

namespace Reject.Warning

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "warning.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_warning"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Warning
