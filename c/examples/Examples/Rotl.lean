/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! A rotation to the left, in C written inline (`inline_c`) with a `static` helper, bound to its
Lean definition with the `lvcc` compiler selected by the option `verified_extern.compiler`
(milestone 1b).

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.Rotl

def rotl.prototype (x : UInt64) (n : UInt8) : UInt64 :=
  let s := n.toUInt64 % 64
  (x <<< s) ||| (x >>> ((64 - s) % 64))

noncomputable def unit := inline_c r#"
#include <stdint.h>

static uint64_t rotate(uint64_t x, unsigned s) { return s == 0 ? x : (x << s) | (x >> (64 - s)); }

uint64_t vx_rotl(uint64_t x, uint8_t n) { return rotate(x, n % 64u); }
"# using "c.json"

theorem rotl.spec : LeanFFI.LeanCImplements [unit] "vx_rotl"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64, .uint8], .uint64⟩ rotl.prototype) := trivial

set_option verified_extern.compiler "lvcc" in
@[verified_extern rotl.spec] def rotl := rotl.prototype

end Examples.Rotl
