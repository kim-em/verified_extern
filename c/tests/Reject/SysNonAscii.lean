/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed
/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `sys_nonascii.c` includes a
header of a system root (`sys.json`'s `vxsys`, `sys_inc/vx_sys_nonascii.h`) with a non-ASCII
character in a comment, which the system level of the raw scan admits (`lean.h` has one), and one
in a string literal, which it refuses: outside a comment, every character outside printable ASCII
is refused at both levels. -/

namespace Reject.SysNonAscii

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "sys_nonascii.c" using "sys.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_sys_nonascii"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SysNonAscii
