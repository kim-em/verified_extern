/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.TestBackend

/-! Reader fixture: the attribute records a wrong `symbol` in the manifest. -/

open VerifiedExternTests

namespace ReaderFixtures.FaultSymbol
def f.prototype (a : UInt64) : UInt64 := a + 1
theorem f.spec : TestImpl "vx_fault_symbol" "scalar" "scalar" f.prototype := trivial
set_option verified_extern.testing.manifestFault "symbol" in
@[verified_extern f.spec] def f := f.prototype
end ReaderFixtures.FaultSymbol
