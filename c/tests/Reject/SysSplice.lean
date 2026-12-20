/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `sys_splice.c` includes a header of a system root
(`sys.json`'s `vxsys`, `sys_inc/vx_sys_splice.h`) whose `#line` directive is split by a backslash, a
space and a newline: clang splices it (quietly, in a system header), so the raw scan of a system
root's headers, which looks for line directives only, splices the same way and refuses it. -/

namespace Reject.SysSplice

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "sys_splice.c" using "sys.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_sys_splice"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SysSplice
