/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit calling
`__builtin_expect`, which clang and lean-c-frontend evaluate alike (`clangBuiltins`, with an integer
literal for its hint), but lean-cc does not evaluate its second operand: an `lvcc` unit may call
the builtins of `lvccBuiltins` only. -/

namespace RejectLvcc.Expect

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "expect.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_expect"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.Expect
