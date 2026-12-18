/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import LeanCFrontendEmbed

/-! The inline unit of the must-fail fixture `Reject.InlineNotLiteral`, which names it through
another constant. No binding: `lean-cfront-embed update-inline` writes its record. -/

namespace Reject.InlineSource

noncomputable def frozen := inline_c r#"#include <stdint.h>
uint64_t vx_reject_inline_not_literal(uint64_t x) { return x; }
"# using "c.json"

end Reject.InlineSource
