/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): a borrowed `ByteArray` parameter; the C
backend takes scalar signatures only until milestones 2–4. (No `LeanSig` describes `f`'s type, so
the spec is about another function; the backend refuses the IR signature first.) -/

namespace Reject.NotScalar

def f.prototype (b : @& ByteArray) : UInt64 := b.size.toUInt64

noncomputable def unit := include_c "scalar.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ fun x => x) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.NotScalar
