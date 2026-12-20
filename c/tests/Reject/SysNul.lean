/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `sys_nul.c` includes a header
of a system root (`sys.json`'s `vxsys`, `sys_inc/vx_sys_nul.h`) with a NUL byte before a `#line` directive. Clang
reads the NUL as whitespace (quietly, in a system header), so the directive is one; the raw scan
refuses a NUL, as every character outside printable ASCII, in a system root's header too. -/

namespace Reject.SysNul

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "sys_nul.c" using "sys.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_sys_nul"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SysNul
