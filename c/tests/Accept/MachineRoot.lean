/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): a unit whose manifest, `machine.json`, has a machine root,
`usr`, as lean-ffi-proofs' header profile does (there, the C library's headers). The roots file
`cfrontend-roots.local.json` beside it binds `usr` to `machine_usr`; scripts/c-backend.sh writes it,
and it is not checked in. The record pins the header read through it by SHA-256, as any other, and
clang searches the root in the manifest's order, as `-isystem`. -/

namespace Accept.MachineRoot

def f.prototype (x : UInt64) : UInt64 := x + 3

noncomputable def unit := include_c "machine_root.c" using "machine.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_machine_root" f.prototype := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.MachineRoot
