/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST FAIL the `verified_extern.o` facet (scripts/c-backend.sh): `unit` is a literal of the
frontend's own shape, with the record, manifest locator and source of `payload.c`, but the
elaborated program of `payload_other.c` (a term elaborator of this file freezes it, with the
frontend's `freezeLit`). The decoder and the reader accept it; the facet's units check elaborates
`payload.c` again with the pinned frontend and refuses a value that is not its freeze. -/

open Lean Elab Term LeanCFrontend.Embed in
/-- The freeze of `payload.c`, with the elaborated program of `payload_other.c`. -/
elab "payload_swap" : term => do
  let f ← getFileName
  let .ok v ← includeIO f "c.json" "payload.c" | throwError "payload.c is not elaborated"
  let .ok w ← includeIO f "c.json" "payload_other.c" | throwError "payload_other.c is not elaborated"
  return freezeLit { v with elaborated := w.elaborated }

namespace Reject.Payload

def f.prototype (x : UInt64) : UInt64 := x + 1

noncomputable def unit : LeanCFrontend.Embed.Included := payload_swap

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_reject_payload"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Reject.Payload
