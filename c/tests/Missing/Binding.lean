/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL (scripts/c-image.sh): a binding in a library (`CMissingFacet`) whose native facets
omit `verified_extern.o`; the link of `c_missing_facet` must fail with the missing-facet
diagnosis. STAND-IN proof (decision 9 a). -/

namespace Missing.Binding

def quadruple.prototype (x : UInt64) : UInt64 := 4 * x

noncomputable def unit := inline_c r#"#include <stdint.h>
uint64_t vx_missing_quadruple(uint64_t x) { return 4 * x; }
"# using "c.json"

theorem quadruple.spec :
    LeanFFI.LeanCImplements [unit] "vx_missing_quadruple"
      (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ quadruple.prototype) := trivial

@[verified_extern quadruple.spec] def quadruple := quadruple.prototype

end Missing.Binding
