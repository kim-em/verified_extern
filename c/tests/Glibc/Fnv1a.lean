/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh, in its disposable copy): a unit of lean-ffi-proofs' header
profile, as their FNV-1a fixture writes it. `lean.json` is their `c/csrc/lean.json` (gnu17,
`NDEBUG`, `bit-field-type` rejected, no elementwise builtins, `"minimalMath": true`) with the C
library's machine root named `vx_usr` rather than `usr`, so that a developer's own binding of `usr`
cannot make it ambiguous; `lean.local.json` (not checked in; scripts/c-backend.sh writes it in its
disposable copy) binds it to `/usr/include`. Without elementwise builtins `lean.h` includes
`<math.h>`: the frontend's minimal one, which includes the C library's (`#include_next`), whose
headers then pass the facet's checks. The record pins this host's C library headers, so it is
rewritten on another host (`lake exe lean-cfront-embed update tests/Glibc/lean.json fnv1a.c`). -/

namespace Glibc.Fnv1a

/-- FNV-1a (64-bit) of the eight bytes of `w`, least significant first. -/
def f.prototype (w : UInt64) : UInt64 := Id.run do
  let mut h : UInt64 := 0xcbf29ce484222325
  for i in [0:8] do
    h := (h ^^^ ((w >>> (8 * i).toUInt64) &&& 0xff)) * 0x100000001b3
  return h

noncomputable def unit := include_c "fnv1a.c" using "lean.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_glibc_fnv1a"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Glibc.Fnv1a
