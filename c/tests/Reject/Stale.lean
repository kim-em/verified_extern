/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the unit is a hand-written
literal whose bytes are not those of `stale.c`, the file it names. -/

namespace Reject.Stale

def f.prototype (x : UInt64) : UInt64 := x

def unit : CFrontend.FrozenUnit :=
  ⟨"stale.c",
    "#include <stdint.h>\nuint64_t vx_reject_stale(uint64_t x) { return x; }\n", false⟩

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_stale" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Stale
