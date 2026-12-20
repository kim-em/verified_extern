/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the attribute (scripts/c-backend.sh): the statement's head is not
`LeanFFI.LeanCImplements` but a definition that unfolds to it, which no backend is registered for
(the head is read as it stands). An application of `LeanCImplements` itself that is a `Prop` has
all three arguments, so the decoder's arity check has no fixture that elaborates. -/

namespace Reject.WrongHead

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "scalar.c" using "c.json"

def Impl := @LeanFFI.LeanCImplements

theorem f.spec : Impl [unit] "vx_reject_scalar"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.WrongHead
