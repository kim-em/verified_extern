/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! Tripling a word, in C written inline (`inline_c`), whose quoted include, `inline_include.h`,
resolves relative to this module's directory, bound to its Lean definition.

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.InlineInclude

def triple.prototype (x : UInt64) : UInt64 := x * 3

noncomputable def unit := inline_c r#"
#include <stdint.h>
#include "inline_include.h"

uint64_t vx_triple(uint64_t x) { return VX_TRIPLE(x); }
"# using "c.json"

theorem triple.spec : LeanFFI.LeanCImplements [unit] "vx_triple"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ triple.prototype) := trivial

@[verified_extern triple.spec] def triple := triple.prototype

end Examples.InlineInclude
