/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet for now (scripts/c-backend.sh), and MUST BUILD once
lean-c-frontend#296 lands: a unit of lean-ffi-proofs' header profile. `lean.json` is their
`c/csrc/lean.json` (at 9a8fa0c) with the C library's machine root named `vx_usr` rather than `usr`,
so that a developer's own binding of `usr` cannot make it ambiguous; `lean.local.json` (not checked
in; scripts/c-backend.sh writes it in its disposable copy) binds it to `/usr/include`.
Without elementwise builtins `lean.h` includes `<math.h>`: the frontend's default wrapper, which
includes the C library's. The unit passes every check of the facet up to the comparison of the two
preprocessed texts, which refuses the wrapper's `#pragma STDC FENV_ROUND`/`FENV_ACCESS`
(lean-c-frontend#296 removes them). The record pins this host's C library headers, so it is
rewritten on another host (`lake exe lean-cfront-embed update tests/Glibc/lean.json fnv1a.c`). -/

namespace Glibc.Fnv1a

/-- FNV-1a (64-bit) of the eight bytes of `w`, least significant first. -/
def f.prototype (w : UInt64) : UInt64 := Id.run do
  let mut h : UInt64 := 0xcbf29ce484222325
  for i in [0:8] do
    h := (h ^^^ ((w >>> (8 * i).toUInt64) &&& 0xff)) * 0x100000001b3
  return h

noncomputable def unit := include_c "fnv1a.c" using "lean.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_glibc_fnv1a" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Glibc.Fnv1a
