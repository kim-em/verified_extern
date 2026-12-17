/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.TestBackend

/-! Reader fixture: `DupA` and `DupB` bind the same symbol and do not import each other. -/

open VerifiedExternTests

namespace ReaderFixtures.DupA
def f.prototype (a : UInt64) : UInt64 := a + 1
theorem f.spec : TestImpl "vx_dup" "scalar" "scalar" f.prototype := trivial
@[verified_extern f.spec] def f := f.prototype
end ReaderFixtures.DupA
