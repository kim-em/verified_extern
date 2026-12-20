/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): a well-formed binding, in the
library `CRejectFlags`, whose `moreLeancArgs` has an option outside the allowlist. -/

namespace Flags.Fine

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := inline_c r#"
#include <stdint.h>

uint64_t vx_reject_flags(uint64_t x) { return x; }
"# using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_flags"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Flags.Fine
