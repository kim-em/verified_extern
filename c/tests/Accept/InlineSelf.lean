/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): the inline unit, whose logical name is
`src/InlineSelf.Accept.InlineSelf.unit.c`, includes the file of the disk at that name, which its
record pins as a read like any other (the unit itself is not a read of its record): clang reads it
too, and the facet must not take it for the unit. -/

namespace Accept.InlineSelf

def f.prototype (x : UInt64) : UInt64 := x + 4

noncomputable def unit := inline_c r#"
#include <stdint.h>
#include "InlineSelf.Accept.InlineSelf.unit.c"

uint64_t vx_accept_inline_self(uint64_t x) { return accept_inline_self(x); }
"# using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_inline_self"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.InlineSelf
