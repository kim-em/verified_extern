/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! Doubling a word, in C written inline (`inline_c`), bound to its Lean definition. The unit's
quoted include, `double.h`, resolves relative to this module's directory.

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.Double

def double.prototype (x : UInt64) : UInt64 := x + x

def unit : CFrontend.FrozenUnit := inline_c r#"
#include <stdint.h>
#include "double.h"

uint64_t vx_double(uint64_t x) { return VX_DOUBLE(x); }
"#

theorem double.spec : LeanFFI.LeanCImplements [unit] "vx_double" double.prototype := trivial

@[verified_extern double.spec] def double := double.prototype

end Examples.Double
