/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `builtin_decl.c` of
`RejectLvcc.BuiltinDecl`, bound at the `clang` level: the unit defines a `static int __builtin_popcount(unsigned)` of its own and calls it. Clang takes the unit's
declaration and lean-c-frontend the builtin, so a unit of either compiler may name a builtin only to
call it (clang's AST may declare no name of a builtin's name space). -/

namespace RejectLvcc.ClangBuiltinDecl

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "builtin_decl.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_builtin_decl"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end RejectLvcc.ClangBuiltinDecl
