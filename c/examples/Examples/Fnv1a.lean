/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! FNV-1a of the eight bytes of a word, in C (`fnv1a.c`), bound to its Lean definition.

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.Fnv1a

def fnv1a.prototype (w : UInt64) : UInt64 :=
  (List.range 8).foldl (init := 0xcbf29ce484222325) fun h i =>
    (h ^^^ ((w >>> (8 * i.toUInt64)) &&& 0xff)) * 0x100000001b3

noncomputable def unit := include_c "fnv1a.c" using "c.json"

theorem fnv1a.spec : LeanFFI.LeanCImplements [unit] "vx_fnv1a_word"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ fnv1a.prototype) := trivial

@[verified_extern fnv1a.spec] def fnv1a := fnv1a.prototype

end Examples.Fnv1a
