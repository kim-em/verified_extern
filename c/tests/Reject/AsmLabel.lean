/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `asm_label.c` defines a
function of another type under another C identifier, renamed to the bound symbol by an assembler
label, so the forced declaration never checks it. -/

namespace Reject.AsmLabel

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "asm_label.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_asm_label"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.AsmLabel
