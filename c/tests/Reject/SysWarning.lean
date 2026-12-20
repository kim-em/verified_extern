/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `sys_warning.c` includes a header of a system root
(`sys.json`'s `vxsys`, `sys_inc/vx_sys_warning.h`) that has a `#warning`. Clang reports no warning in
a system header, even under `-Werror`; lean-c-frontend reports `#warning` there, and writes the
record anyway, so the units check refuses the frontend's warning. -/

namespace Reject.SysWarning

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "sys_warning.c" using "sys.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_sys_warning"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SysWarning
