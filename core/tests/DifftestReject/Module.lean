/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExternTests.ModDef
public import VerifiedExtern.Difftest
public meta import VerifiedExtern.DifftestGen

/-! Must fail (`scripts/difftest.sh`): in a `module`, the bindings behind an import's private
imports are not loaded, so a difftest here could miss them. -/

verified_extern_difftest_main
