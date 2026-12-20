/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh, in its disposable copy, as `Glibc.Fnv1a`): a `clang` unit that
includes the toolchain's `lean.h`, which is not strictly conforming C (`LEAN_CASSERT(…);` leaves a
`;` at file scope), at the pinned GNU dialect (`-std=gnu17`). Without elementwise builtins `lean.h`
includes `<math.h>`, the frontend's minimal one, and through it the C library's, so the unit's
manifest is lean-ffi-proofs' profile (`lean.json`, with the machine root `vx_usr`). The unit also
checks that dialect (`__GNUC__`, `__STDC_VERSION__` of C17, no `__STRICT_ANSI__`), so it fails at
`-std=c11`, `-std=gnu11` or `-std=c17`. -/

namespace Glibc.LeanHeader

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit := include_c "lean_header.c" using "lean.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_glibc_lean_header"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Glibc.LeanHeader
