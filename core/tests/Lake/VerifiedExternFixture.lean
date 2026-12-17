/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: a workspace module under the root `Lake`, which is not the toolchain's, so its
extern entries are audited like any other module's. -/

namespace Lake.VerifiedExternFixture
@[extern "vx_unverified_lake"] opaque unverified (a : UInt64) : UInt64
end Lake.VerifiedExternFixture
