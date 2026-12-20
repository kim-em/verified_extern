/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed
import SkipKernel.Lemma

/-! MUST FAIL the replay (scripts/c-image.sh): the spec is proved from `SkipKernel.bogus`, which
the kernel never checked. The attribute (kernel checking is on here, and the axioms are the
standard ones), the reader, the facet and the image check accept it; the replay re-runs the kernel
on the spec's closure and refuses `SkipKernel.bogus`. -/

namespace SkipKernel.Binding

def triple.prototype (x : UInt64) : UInt64 := 3 * x

noncomputable def unit := inline_c r#"#include <stdint.h>
uint64_t vx_skip_kernel_triple(uint64_t x) { return 3 * x; }
"# using "c.json"

theorem triple.spec :
    LeanFFI.LeanCImplements [unit] "vx_skip_kernel_triple"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ triple.prototype) :=
  SkipKernel.bogus.elim

@[verified_extern triple.spec] def triple := triple.prototype

end SkipKernel.Binding
