/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/

/-! Inductive types whose generated `ctorIdx` and `ctorIdx._impl` the semantic audit must accept
(`scripts/AxiomAudit.lean`): an empty one, and one with parameters and an index. -/

namespace VerifiedExternTests.AuditSamples
inductive NothingHere : Type

inductive Indexed (α : Type) : Nat → Type
  | nil : Indexed α 0
  | cons {n : Nat} (a : α) (t : Indexed α n) : Indexed α (n + 1)
  | other (n : Nat) : Indexed α n
end VerifiedExternTests.AuditSamples
