/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.Fnv1a

/-! MUST FAIL the `verified_extern.o` facet's reader (scripts/c-backend.sh): a mismatched symbol,
a later module that declares the verified symbol `vx_fnv1a_word` as an ordinary extern of another
type. -/

namespace Reject.OtherExtern

@[extern "vx_fnv1a_word"] opaque fake : UInt32 → UInt32

end Reject.OtherExtern
