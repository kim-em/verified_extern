/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lake
open Lake DSL System

/-! Milestone 0 (PLAN.md): `lean-cc -S` output read by `include_asm`, proved with `asm_exec` and
bound with `@[asm_extern]`, as `asm_extern`'s SipHash example does with clang's output. -/

package verified_extern_phase0 where
  leanOptions := #[⟨`warningAsError, true⟩, ⟨`autoImplicit, false⟩]

require asm_extern from git "https://github.com/kim-em/asm_extern" @ "d071f4cd1bb110fc6b46b596b31c5072746a6243"

module_data asm_extern.o : FilePath

/-- The `include_asm` sources: a change to either file re-elaborates the modules that read it. -/
input_dir phase0_sources where
  path := "Phase0"
  filter := .extension (.mem #["s"])

lean_lib Phase0 where
  globs := #[.submodules `Phase0]
  needs := #[phase0_sources]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.asm_extern.o]

/-- Calls the bound `vx_mix`; `lake run asm_extern_imagecheck phase0_demo` checks its image. -/
@[default_target] lean_exe phase0_demo where
  root := `Main
