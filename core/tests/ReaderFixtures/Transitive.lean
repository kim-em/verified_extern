/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import ReaderFixtures.FaultSymbol

/-! Reader fixture: a module with no bindings of its own, which imports a module with a faulty one.
Reading it alone must still check (and reject) the imported binding. -/

namespace ReaderFixtures.Transitive
def unrelated : Nat := 0
end ReaderFixtures.Transitive
