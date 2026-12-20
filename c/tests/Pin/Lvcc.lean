/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! The wrong-pin fixtures (scripts/c-backend.sh): an `lvcc` unit of `CLvccPin`, whose modules take
the lean-cc under `c/.lake/lean-cc-fixture`, where the script installs scratch copies of the pinned
one. It builds with a copy of the installation, and fails with a `pin.json` that gives another
digest or another commit. -/

namespace Pin.Lvcc

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "pin_lvcc.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_pin_lvcc"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end Pin.Lvcc
