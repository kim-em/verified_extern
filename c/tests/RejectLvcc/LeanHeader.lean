/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): an `lvcc` unit that includes
`lean.h`. After clang's preprocessing, `lean.h` leaves in the snapshot `max_align_t`'s
`__clang_max_align_nonce1`, an identifier reserved to the implementation, and `#pragma clang
diagnostic` lines, a directive lean-cc would read itself, so the facet refuses the snapshot before
lean-cc runs. (Read by lean-cc directly, `lean.h` is not inside its slices either: at the pinned
`-std=gnu17` its file-scope `;` parses, but its atomics give `[profile.atomics]`; at `-std=c11`, its
`LEAN_CASSERT` gave `[parse.empty-declaration]`.) -/

namespace RejectLvcc.LeanHeader

def f.prototype (x : UInt64) : UInt64 := x

noncomputable def unit := include_c "lean_header.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_lvcc_lean_h" f.prototype := trivial

@[verified_extern (compiler := lvcc) f.spec] def f := f.prototype

end RejectLvcc.LeanHeader
