/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Phase0.Mix

/-! The axioms of milestone 0's theorems: the standard three at most. -/

/-- info: 'Phase0.mixNormalised.spec' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Phase0.mixNormalised.spec

/-- info: 'Phase0.mixNormalised_admits' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms Phase0.mixNormalised_admits
