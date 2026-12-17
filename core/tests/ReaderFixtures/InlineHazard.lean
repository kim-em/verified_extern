/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: an inline extern pattern that pastes an identifier together, so it can name a
verified symbol without spelling it. -/

namespace ReaderFixtures.InlineHazard
@[extern c inline "v ## x_add(#1, #2)"] opaque pasted (a b : UInt64) : UInt64
end ReaderFixtures.InlineHazard
