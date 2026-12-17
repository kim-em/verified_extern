/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExtern
public meta import VerifiedExtern

/-!
# A backend registered in the process but not recorded in its module

Its initializer registers a callback, but the module does not run `verified_extern_backend`, so
its artifact records no registration and the attribute must not use it (`Reject.lean`).
-/

open Lean VerifiedExtern

public section

namespace VerifiedExternTests

/-- A statement with no content, for tests. -/
@[expose] def UnrecordedImpl {α : Sort _} (_f : α) : Prop := True

meta initialize registerBackend {
  id := `VerifiedExternTests.unrecorded, name := "unrecorded", head := ``UnrecordedImpl,
  module := `VerifiedExternTests.UnrecordedBackend, symbolPrefix := "vx_",
  check := fun _ => return { symbol := "vx_unrecorded" } }

end VerifiedExternTests
