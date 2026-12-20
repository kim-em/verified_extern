/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit outside
`lean-cc`'s current language slices (a thread-local object, which clang compiles). `lean-cc`
refuses it with an error naming the construct, and the facet reports that error. -/

namespace RejectLvcc.ThreadLocal

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "thread_local.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_tls"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.ThreadLocal
