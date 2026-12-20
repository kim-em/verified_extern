/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `split_digraph.c` splits the
digraph `%:` with a backslash and a newline, so that after line splicing it is a `#line` that hides
an assembler label. -/

namespace Reject.SplitDigraph

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "split_digraph.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_split_digraph"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.SplitDigraph
