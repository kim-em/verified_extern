/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lake
open Lake DSL System

/-! The `verified_extern` manual, a Verso document. `lake exe manual` writes the HTML to `_out/`. -/

package verified_extern_manual where
  leanOptions := #[⟨`warningAsError, true⟩]
  -- The `verified_extern.o` facet's `verified_extern_c_units` imports each module from the
  -- build directories, so with the artifact cache on, the cached `.olean` files must be
  -- restored there.
  restoreAllArtifacts := true

require verso from git "https://github.com/leanprover/verso" @ "v4.37.0"

require verified_extern_c from "../c"

/-- The C backend's facet, which compiles each module's frozen C unit with clang. -/
module_data verified_extern.o : FilePath

/-- The chapters' C units: a change re-elaborates the chapter that freezes it. -/
input_file double_c where
  path := "Manual/double.c"
  text := true

lean_lib Manual where
  needs := #[double_c]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

@[default_target] lean_exe manual where
  root := `Main
