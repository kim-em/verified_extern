/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExternTests.TestBackend

/-! Reader fixture, with `HiddenAxiom`: a spec proved from an axiom, in a `module`, so that a
module importing it sees the spec's statement but not its proof. -/

open VerifiedExternTests

public section

namespace ReaderFixtures.HiddenAxiomProof

def f.prototype (a : UInt64) : UInt64 := a + 3

/-- Not one of the standard axioms. -/
axiom hidden : TestImpl "vx_hidden_axiom" "scalar" "scalar" f.prototype

theorem f.spec : TestImpl "vx_hidden_axiom" "scalar" "scalar" f.prototype := hidden

end ReaderFixtures.HiddenAxiomProof
