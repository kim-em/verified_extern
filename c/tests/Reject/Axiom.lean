/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the attribute (scripts/c-backend.sh): the spec depends on an axiom other than the
standard three. -/

namespace Reject.Axiom

def double.prototype (x : UInt64) : UInt64 := 2 * x

def unit := inline_c r#"#include <stdint.h>
uint64_t vx_reject_axiom(uint64_t x) { return 2 * x; }
"#

axiom trustMe : LeanFFI.LeanCImplements [unit] "vx_reject_axiom" double.prototype

theorem double.spec : LeanFFI.LeanCImplements [unit] "vx_reject_axiom" double.prototype := trustMe

@[verified_extern double.spec] def double := double.prototype

end Reject.Axiom
