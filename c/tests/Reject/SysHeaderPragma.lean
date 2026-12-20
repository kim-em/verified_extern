/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `sys_header_pragma.c` includes a header of a
user root (`sysuser.json`'s `vxuser`, `user_inc/vx_user_pragma.h`) that expands a system header's
macro whose expansion is `_Pragma("GCC system_header")`: clang makes the rest of the user header a
system header (its warnings quiet), which its line markers say with the flag `3`. The user header
spells no pragma, and the frontend consumes it, so neither text has one; the line-marker check
refuses a user file with the flag `3`. -/

namespace Reject.SysHeaderPragma

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "sys_header_pragma.c" using "sysuser.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_sys_header_pragma"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SysHeaderPragma
