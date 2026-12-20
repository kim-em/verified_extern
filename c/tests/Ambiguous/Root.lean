/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL (scripts/c-image.sh): the root of the executable `c_ambiguous_root` and a module of
the library `CAmbiguousRoot`, so Lake would link it once for both. A module of its own, so that
the executable root, whose trace has the executable's `extraDepTargets` and not a library's, never
shadows a module that a real library revalidates (a direct `lake build` of a module takes the
executable's root first). -/

namespace Ambiguous.Root

def f.prototype (x : UInt64) : UInt64 := x + 5

noncomputable def unit := inline_c r#"
#include <stdint.h>

uint64_t vx_ambiguous_root(uint64_t x) { return x + 5; }
"# using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_ambiguous_root"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Ambiguous.Root

def main : IO Unit := IO.println (Ambiguous.Root.f 1)
