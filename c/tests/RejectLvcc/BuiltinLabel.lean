/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit with a label
named `__builtin_popcount`. Clang emits a label as a `LabelStmt`, not a declaration, and both
compilers accept it; but an allowlisted builtin's name may only be called. -/

namespace RejectLvcc.BuiltinLabel

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "builtin_label.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_builtin_label"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.BuiltinLabel
