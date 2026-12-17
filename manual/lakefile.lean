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

/-! ## Files the chapters read

The `leanFile` and `cFile` blocks read these files while a chapter is elaborated. Each is
declared here and listed in `needs`, so a change to one rebuilds the chapters. A block that reads
a file not declared here is an error (`Manual.FileListing.requireInput`).

`Manual/double.h` is a symbolic link to `c/examples/Examples/double.h`: the chapter elaborates
`Double.lean`, whose inline unit includes `"double.h"`, and the facet resolves quoted includes
relative to the chapter's directory. -/

input_file example_double where
  path := "../c/examples/Examples/Double.lean"
  text := true

input_file example_double_h where
  path := "../c/examples/Examples/double.h"
  text := true

lean_lib Manual where
  needs := #[example_double, example_double_h]
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]

@[default_target] lean_exe manual where
  root := `Main
