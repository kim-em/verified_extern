/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed
import Reject.InlineSource

/-! MUST FAIL the attribute (scripts/c-backend.sh): an inline unit whose value is not the literal
that `inline_c` writes, but another constant (`Reject.InlineSource.frozen`, of a module without
bindings, so that `lean-cfront-embed update-inline` can write its record). -/

namespace Reject.InlineNotLiteral

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit : LeanCFrontend.Embed.Included := Reject.InlineSource.frozen

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_inline_not_literal"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) :=
  trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.InlineNotLiteral
