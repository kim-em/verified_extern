/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit calling
`__builtin_constant_p` of a file-scope `static const int`, which clang at `-O2` folds to 1 and
lean-cc to 0. Both accept the unit, so the snapshot may call only the builtins whose meaning the two
compilers agree on (`lvccBuiltins`). -/

namespace RejectLvcc.ConstantP

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "constant_p.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_constant_p"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.ConstantP
