/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): a `clang` unit calling
`__builtin_constant_p` of a file-scope `static const int`, which clang at `-O2` folds to 1 and
lean-c-frontend to 0 (so the frozen program returns `x`, and clang's object `x + 1`). The builtins
of a unit, at either level, are those both compilers evaluate alike (`clangBuiltins`). -/

namespace Reject.ConstantP

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "constant_p.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_constant_p"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.ConstantP
