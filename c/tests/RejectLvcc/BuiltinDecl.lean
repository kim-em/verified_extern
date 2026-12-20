/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit that defines a
`static int __builtin_popcount(unsigned)` of its own and calls it. Clang calls the unit's function,
lean-cc the builtin, and both accept the unit; so an `lvcc` unit may name a builtin only to call it
(clang's AST of the snapshot may declare no reserved name the unit wrote). -/

namespace RejectLvcc.BuiltinDecl

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "builtin_decl.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_builtin_decl"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.BuiltinDecl
