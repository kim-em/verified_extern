/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture that must be accepted: a verified prefix in the middle of an extern or export
name cannot name a verified symbol. -/

namespace ReaderFixtures.MidPrefix
@[export helper_vx_statistics] def stats (a : UInt64) : UInt64 := a * 3
@[extern "helper_vx_other"] opaque other (a : UInt64) : UInt64
end ReaderFixtures.MidPrefix
