/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Examples.SipHash
import Examples.Fnv1a
import Examples.Double
import Examples.InlineInclude
import Examples.Mix
import Examples.Rotl

/-! The examples' difftest: each C binding against its compiled Lean prototype. The image is mixed:
`Examples.Mix` and `Examples.Rotl` are compiled by `lean-cc` (`lvcc`), the others by clang. -/

verified_extern_difftest_main
