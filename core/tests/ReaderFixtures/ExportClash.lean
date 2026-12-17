/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: another declaration exports the symbol of a verified extern. -/

namespace ReaderFixtures.ExportClash
@[export vx_add] def clash (a b : UInt64) : UInt64 := a * b
end ReaderFixtures.ExportClash
