/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.TestBackend

/-! Reader fixture: the manifest records a well-shaped `TestImpl` theorem with the same symbol,
ownership list and function, but another result class, so only the validator's result-class
check rejects it. -/

open VerifiedExternTests

namespace ReaderFixtures.SpecResult
def f.prototype (a : UInt64) : UInt64 := a + 1
theorem other.spec : TestImpl "vx_spec_result" "scalar" "owned" f.prototype := trivial
theorem f.spec : TestImpl "vx_spec_result" "scalar" "scalar" f.prototype := trivial
set_option verified_extern.testing.manifestFault "spec:ReaderFixtures.SpecResult.other.spec" in
@[verified_extern f.spec] def f := f.prototype
end ReaderFixtures.SpecResult
