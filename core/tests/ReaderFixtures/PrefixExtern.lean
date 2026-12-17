/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: an ordinary extern in the verified prefix `vx_`. -/

namespace ReaderFixtures.PrefixExtern
@[extern "vx_unverified"] opaque unverified (a : UInt64) : UInt64
end ReaderFixtures.PrefixExtern
