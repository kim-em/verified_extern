/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed
/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `sys_impersonate.c` includes a
header of a system root (`sys.json`'s `vxsys`, `sys_inc/vx_sys_impersonate.h`) that gives a line
with an assembler label (renaming a function of another type to the bound symbol) to the
toolchain's `<stdint.h>`, by a pair of GNU line markers that push it and pop back. The raw scan
refuses the marker (a line directive, in a system root's header too). Were one missed, nothing
would be gained: no file's lines are skipped, so the snapshot scan (`sourceProblem?`) refuses the
`__asm__` on a toolchain header's line as on any other. -/

namespace Reject.SysImpersonate

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "sys_impersonate.c" using "sys.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_sys_impersonate"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SysImpersonate
