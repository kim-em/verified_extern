/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `gnu_asm.c` renames a function
of another type to the bound symbol by an assembler label spelled `asm`, a keyword only in the
pinned GNU dialect (`-std=gnu17`; `Reject.AsmLabel` spells it `__asm__`). -/

namespace Reject.GnuAsm

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "gnu_asm.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_gnu_asm"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.GnuAsm
