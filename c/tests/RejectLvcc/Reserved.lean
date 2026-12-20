/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit whose snapshot
names `__PIE__`, an ordinary identifier for clang at the pinned flags (`-fPIC` defines `__PIC__`
only), which lean-cc's preprocessor defines as a macro at a PIE level. lean-cc compiles clang's
snapshot, so its text may name no identifier that lean-cc could predefine. -/

namespace RejectLvcc.Reserved

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "reserved.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_reserved"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.Reserved
