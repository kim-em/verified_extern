/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.Fnv1a

/-! MUST FAIL the `verified_extern.o` facet's reader (scripts/c-backend.sh): a later module
replaces a verified declaration by a `@[csimp]` lemma, so compiled callers would run `other` instead
of the C unit. The replacement is even correct (`other` is the prototype); the reader refuses it
all the same. (`implemented_by` cannot be added to a declaration of an imported module: Lean
refuses it.) -/

namespace Reject.Override

def other (w : UInt64) : UInt64 := Examples.Fnv1a.fnv1a.prototype w

@[csimp] theorem fnv1a_eq_other : @Examples.Fnv1a.fnv1a = @other := rfl

end Reject.Override
