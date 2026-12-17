/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExternTests.TestBackend

/-! A verified extern declared in a `module`, for `ModUse`. -/

open VerifiedExternTests

public section

namespace VerifiedExternTests.ModDef

def dbl.prototype (a : UInt64) : UInt64 := a + a
theorem dbl.spec : TestImpl "vx_dbl" "scalar" "scalar" dbl.prototype := trivial
@[verified_extern dbl.spec] def dbl := dbl.prototype

end VerifiedExternTests.ModDef
