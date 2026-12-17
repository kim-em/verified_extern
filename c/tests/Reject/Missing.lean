/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): the unit is a hand-written
literal naming `missing.c`, which does not exist. -/

namespace Reject.Missing

def f.prototype (x : UInt64) : UInt64 := x

def unit : CFrontend.FrozenUnit :=
  ⟨"missing.c",
    "#include <stdint.h>\nuint64_t vx_reject_missing(uint64_t x) { return x; }\n", false⟩

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_missing" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Missing
