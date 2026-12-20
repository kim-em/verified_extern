/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit inside lean-cc's
slices with an unused local. lean-cc compiles it without a diagnostic; the clang gate, which an
`lvcc` unit keeps, refuses it (`-Werror,-Wunused-variable`). -/

namespace RejectLvcc.UnusedLocal

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "unused_local.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_unused_local"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.UnusedLocal
