/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternC
import LeanCFrontendEmbed

/-! MUST BUILD (scripts/c-backend.sh): the declaration's type spells `UInt64` through an ordinary
alias (`def Word := UInt64`), which the compiler unfolds (at transparency `.all`) to the scalar IR
signature `UInt64 → UInt64`; the signature check compares at the same transparency
(`Statement.checkDecl`). -/

namespace Accept.Alias

def Word : Type := UInt64

def f.prototype (x : Word) : Word := x

noncomputable def unit := include_c "alias.c" using "c.json"

theorem f.spec : LeanFFI.LeanCImplements [unit] "vx_accept_alias"
    (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f.prototype) := trivial

@[verified_extern f.spec] def f := f.prototype

end Accept.Alias
