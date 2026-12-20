/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `sys_apos.c` includes a header of a system
root (`sys.json`'s `vxsys`, `sys_inc/vx_sys_apos.h`) whose `#include <vx_sys_it's.h>`, a header
name with an apostrophe (one token for clang), is followed by a `#line` on the next line. The raw
scan reads the header name as one token, not as the start of a character literal that would hide
the line end, and refuses the directive. -/

namespace Reject.SysApostrophe

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "sys_apos.c" using "sys.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_sys_apos"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SysApostrophe
