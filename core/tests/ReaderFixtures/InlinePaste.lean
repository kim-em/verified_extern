/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: an inline extern pattern with a placeholder next to an identifier character,
which pastes the argument into a name. -/

namespace ReaderFixtures.InlinePaste
@[extern c inline "(v#1)"] opaque pasted (a : UInt64) : UInt64
end ReaderFixtures.InlinePaste
