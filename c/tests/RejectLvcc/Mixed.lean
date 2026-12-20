/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): one unit whose two bindings
select different compilers (`clang` by default, and `lvcc`). The attribute accepts each; the facet
compiles a unit with one compiler only. -/

namespace RejectLvcc.Mixed

def f.prototype (x : UInt64) : UInt64 := x
def g.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "mixed.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_mixed_f"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial
theorem g.spec : LeanFFI.LeanCImplements [unit] "vx_reject_mixed_g"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ g.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype
@[verified_extern (compiler := lvcc) g.spec] def g := g.prototype

end RejectLvcc.Mixed
