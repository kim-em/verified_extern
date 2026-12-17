/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern
public meta import VerifiedExtern

/-!
# Backends whose callbacks the attribute must not use (`Reject.lean`)

`UnrecordedImpl`'s initializer registers a callback, but the module records no registration for
it. `StaleImpl`'s registration is recorded, but its callback carries another token.
-/

open Lean VerifiedExtern

public section

namespace VerifiedExternTests

/-- A statement with no content, for tests. -/
@[expose] def UnrecordedImpl {α : Sort _} (_f : α) : Prop := True

meta initialize registerBackend {
  id := `VerifiedExternTests.unrecorded, name := "unrecorded", head := ``UnrecordedImpl,
  module := `VerifiedExternTests.UnrecordedBackend, token := "", symbolPrefix := "vx_",
  check := fun _ => return { symbol := "vx_unrecorded" } }

/-- A statement with no content, for tests. -/
@[expose] def StaleImpl {α : Sort _} (_f : α) : Prop := True

-- Recorded, but the callback carries another token: as a callback from another build of this
-- module would.
verified_extern_backend VerifiedExternTests.stale for VerifiedExternTests.StaleImpl

meta initialize registerBackend {
  id := `VerifiedExternTests.stale, name := "stale", head := ``StaleImpl,
  module := `VerifiedExternTests.UnrecordedBackend, token := "another build",
  symbolPrefix := "vx_", check := fun _ => return { symbol := "vx_stale" } }

end VerifiedExternTests
