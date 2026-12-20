/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! One step of xorshift64, in C (`xorshift.c`, which includes `xorshift_shifts.h` by a quoted
include), bound to its Lean definition.

Imported by neither `c_examples_demo` nor `c_examples_difftest`: its `verified_extern.o` facet runs
for them only because the library's static archive (`Examples:static`) requests every module's
native facets (scripts/c-backend.sh). `c_examples_unreferenced` imports it without calling it, for
the image check's link profile (scripts/c-image.sh).

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.Xorshift

def xorshift64.prototype (x : UInt64) : UInt64 :=
  let x := x ^^^ (x <<< 13)
  let x := x ^^^ (x >>> 7)
  x ^^^ (x <<< 17)

noncomputable def unit := include_c "xorshift.c" using "c.json"

theorem xorshift64.spec : LeanFFI.LeanCImplements [unit] "vx_xorshift64"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ xorshift64.prototype) :=
  trivial

@[verified_extern xorshift64.spec] def xorshift64 := xorshift64.prototype

end Examples.Xorshift
