/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit that includes
`lean.h`, which clang reads but `lean-cc` (at the pin) does not: `lean.h`'s allocator header uses
attributes outside its slices. -/

namespace RejectLvcc.LeanHeader

def f.prototype (x : UInt64) : UInt64 := x

def unit := include_c "lean_header.c"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_lean_h" f.prototype := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.LeanHeader
