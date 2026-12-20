/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): the inline unit includes its sibling `unit.c`, which the
facet must find next to this module, not its own copy of the unit; and that `__FILE__` is the
inline unit's logical name, `src/SiblingUnit.Accept.SiblingUnit.unit.c`, for clang as for the
frontend. -/

namespace Accept.SiblingUnit

def f.prototype (x : UInt64) : UInt64 := x + 2

noncomputable def unit := inline_c r#"
#include <stdint.h>
#include "unit.c"

_Static_assert(sizeof(__FILE__) == sizeof("src/SiblingUnit.Accept.SiblingUnit.unit.c"), "the inline name");

uint64_t vx_accept_sibling_unit(uint64_t x) { return accept_sibling(x); }
"# using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_sibling_unit"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.SiblingUnit
