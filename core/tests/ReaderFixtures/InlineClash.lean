/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: an ordinary `inline` extern whose C pattern calls a verified symbol. -/

namespace ReaderFixtures.InlineClash
@[extern c inline "vx_add(#1, #2)"] opaque viaInline (a b : UInt64) : UInt64
end ReaderFixtures.InlineClash
