/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! Doubling a word, in C written inline (`inline_c`), bound to its Lean definition.

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.Double

def double.prototype (x : UInt64) : UInt64 := x + x

noncomputable def unit := inline_c r#"
#include <stdint.h>

uint64_t vx_double(uint64_t x) { return x + x; }
"# using "c.json"

theorem double.spec : LeanFFI.LeanCImplements [unit] "vx_double"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ double.prototype) := trivial

@[verified_extern double.spec] def double := double.prototype

end Examples.Double
