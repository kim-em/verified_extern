/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): a unit whose manifest, `machine.json`, has a machine root,
`vx_fixture` (lean-ffi-proofs' header profile has one too, `usr`, for the C library's headers).
`machine.local.json` binds it to `machine_inc`, by a path relative to the working directory, as
lean-c-frontend reads such a binding; scripts/c-backend.sh writes it (it is not checked in), once
for a build from this package and once for a build from a consumer workspace that requires this
package (the record check, the elaboration and the units check all resolve it from the build's
working directory). The record pins the header read through the root by SHA-256, as any other,
and clang searches the root in the manifest's order, as `-isystem`. -/

namespace Accept.MachineRoot

def f.prototype (x : UInt64) : UInt64 := x + 3

noncomputable def unit := include_c "machine_root.c" using "machine.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_machine_root"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.MachineRoot
