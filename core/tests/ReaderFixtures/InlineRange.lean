/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: an inline extern pattern with a placeholder past its arguments, for which Lean
substitutes nothing, so `v#3x_add` would become `vx_add`. -/

namespace ReaderFixtures.InlineRange
@[extern c inline "(#1 + #3)"] opaque outOfRange (a : UInt64) : UInt64
end ReaderFixtures.InlineRange
