/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import ReaderFixtures.HiddenAxiomProof

/-! Reader fixture: the binding's spec is proved, in the imported `module`
`ReaderFixtures.HiddenAxiomProof`, from the axiom `hidden`. The attribute, which sees only the
spec's statement here (its proof is the imported module's private part), cannot collect its axioms
and leaves them to the reader (`VerifiedExtern.Attr`); the reader, which imports the proof, refuses
the axiom (scripts/reader-fixtures.sh). -/

public section

namespace ReaderFixtures.HiddenAxiom

@[verified_extern ReaderFixtures.HiddenAxiomProof.f.spec]
def f := ReaderFixtures.HiddenAxiomProof.f.prototype

end ReaderFixtures.HiddenAxiom
