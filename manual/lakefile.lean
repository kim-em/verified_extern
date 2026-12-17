/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lake
open Lake DSL System

/-! The `verified_extern` manual, a Verso document. `lake exe manual` writes the HTML to `_out/`. -/

package verified_extern_manual where
  leanOptions := #[⟨`warningAsError, true⟩]

require verso from git "https://github.com/leanprover/verso" @ "v4.37.0"

require verified_extern_c from "../c"

/-- The C backend's facet, which compiles each module's frozen C unit with clang. -/
module_data verified_extern.o : FilePath

lean_lib Manual where
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

@[default_target] lean_exe manual where
  root := `Main
