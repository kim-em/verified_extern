/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the attribute (scripts/c-backend.sh): an inline unit whose source is not the literal
that `inline_c` writes, but another constant. -/

namespace Reject.InlineNotLiteral

def f.prototype (x : UInt64) : UInt64 := x

def source : String := r#"#include <stdint.h>
uint64_t vx_reject_inline_not_literal(uint64_t x) { return x; }
"#

def unit : CFrontend.FrozenUnit := ⟨"", source, true⟩

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_inline_not_literal" f.prototype :=
  trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.InlineNotLiteral
