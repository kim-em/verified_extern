/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `sys_query_read.c` includes a header of a system root
(`sys.json`'s `vxsys`, `sys_inc/vx_sys_query.h`) that includes an empty header if
`__has_attribute(enable_if)`, which clang answers 1 and lean-c-frontend 0. The preprocessed tokens
are the same on both sides; only the files read differ, and clang's dependency list, which must be
the record's reads, refuses it. -/

namespace Reject.SysQueryRead

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "sys_query_read.c" using "sys.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_sys_query_read"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SysQueryRead
