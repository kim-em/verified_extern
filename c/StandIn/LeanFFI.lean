/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import StandIn.LeanCFrontend

/-!
# STAND-IN for `lean-ffi-proofs` milestone 1 (`LeanCImplements`)

**Not for merging.** Decision 9 (a); see `StandIn.LeanCFrontend`.

The real `LeanFFI.LeanCImplements units sym spec` states that the symbol `sym` of the C
`units`, in `lean-verified-c-compiler`'s C semantics (`C.CImplements`), implements the
`LeanFnSpec` `spec` (`LeanFnSpec.of f.prototype`, with its ownership list and coverage proofs).
This stand-in has the same head and argument order for the units and the symbol, takes the Lean
function itself in place of the spec, and states nothing (`True`): everything built on it checks
the plumbing only.
-/

public section

namespace LeanFFI

/-- STAND-IN: states nothing. -/
@[expose] def LeanCImplements {α : Sort _} (_units : List LeanCFrontend.CUnit) (_sym : String)
    (_f : α) : Prop := True

end LeanFFI
