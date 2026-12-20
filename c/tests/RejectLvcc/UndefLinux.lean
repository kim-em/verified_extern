/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit that undefines
`linux`, which clang predefines at the pinned `-std=gnu17` (the unit checks that it does), and
names it. The snapshot then has the
identifier `linux`, which `lean-cc`'s preprocessor (the host gcc's, at the same dialect) would
expand to 1, so the facet refuses the snapshot before lean-cc runs. -/

namespace RejectLvcc.UndefLinux

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "undef_linux.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_undef_linux"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) :=
  trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.UndefLinux
