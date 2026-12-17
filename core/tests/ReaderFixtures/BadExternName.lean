/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.Attr

/-! Reader fixture: an ordinary extern whose name is not a canonical C identifier (EmitC writes it
verbatim, so ` vx_add` names the verified symbol). -/

namespace ReaderFixtures.BadExternName
@[extern " vx_add"] opaque spaced (a b : UInt64) : UInt64
end ReaderFixtures.BadExternName
