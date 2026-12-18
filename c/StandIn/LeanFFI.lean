/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

/-!
# STAND-IN for `lean-ffi-proofs` milestone 1 (`LeanCImplements`)

**Not for merging.** Decision 9 (a): the C backend is built ahead of its producers against
stand-ins shaped like their planned interfaces; this one is replaced by the real one when it is
published (STATUS.md, *Waiting on*), and this module is deleted.

The real `LeanFFI.LeanCImplements units sym spec` states that the symbol `sym` of the C
`units`, in `lean-verified-c-compiler`'s C semantics (`C.CImplements`), implements the
`LeanFnSpec` `spec` (`LeanFnSpec.of f.prototype`, with its ownership list and coverage proofs).
This stand-in has the same head and argument order for the units and the symbol, takes the Lean
function itself in place of the spec, and states nothing (`True`): everything built on it checks
the plumbing only. The units' type is a parameter, `β`: they are lean-c-frontend's
`LeanCFrontend.Embed.Included` (`include_c`, `inline_c`), which this `module` cannot name, since
the frontend's files are not modules; the C backend requires `β` to be that type
(`VerifiedExternC.Statement.decode`).
-/

public section

namespace LeanFFI

/-- STAND-IN: states nothing. -/
@[expose] def LeanCImplements {α : Sort _} {β : Type} (_units : List β) (_sym : String)
    (_f : α) : Prop := True

end LeanFFI
