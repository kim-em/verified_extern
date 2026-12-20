/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): the declaration's type is a structure wrapping
`UInt64`. The compiler represents the one-field structure by its field, so the IR signature is
scalar, but the structure is not definitionally `UInt64`, so the spec's signature
(`UInt64 → UInt64`) is not the declaration's type, and no `LeanSig` describes it. -/

namespace Reject.StructWrapper

structure Word where
  val : UInt64

def f.prototype (x : Word) : Word := x

noncomputable def unit := include_c "scalar.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ fun x => x) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.StructWrapper
