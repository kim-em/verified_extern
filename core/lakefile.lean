/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import Lake
open Lake DSL System

package verified_extern_core where
  leanOptions := #[⟨`autoImplicit, false⟩, ⟨`relaxedAutoImplicit, false⟩,
    ⟨`warningAsError, true⟩]

@[default_target] lean_lib VerifiedExtern

lean_lib VerifiedExternTests where
  srcDir := "tests"
  globs := #[.submodules `VerifiedExternTests]

lean_lib VerifiedExternTools where
  globs := #[.submodules `VerifiedExternTools]

lean_exe verified_extern_read where
  root := `VerifiedExternTools.Read
  supportInterpreter := true

/-- The reader with the test backends' validators (scripts/reader-fixtures.sh). -/
lean_exe verified_extern_read_test where
  srcDir := "tests"
  root := `VerifiedExternTestReader
  supportInterpreter := true

/-- Modules the reader must reject (scripts/reader-fixtures.sh). Not part of the tests. -/
lean_lib ReaderFixtures where
  srcDir := "tests"
  globs := #[.submodules `ReaderFixtures]

/-- A workspace module under the root `Lake`, which the reader must audit
(scripts/reader-fixtures.sh). -/
lean_lib LakeRootFixture where
  srcDir := "tests"
  roots := #[`Lake.VerifiedExternFixture]

/-! ## The difftest (scripts/difftest.sh)

The test bindings have no proof about real code (their statement is `True`), but the difftest
needs objects to call: `tests/difftest/impls.c` implements every test binding the difftest
executables import, as its prototype says, and `vx_wrong` wrongly. -/

/-- The C implementations of the test bindings, compiled by the toolchain's C compiler. -/
target difftest_impls pkg : FilePath := do
  let src ← inputTextFile <| pkg.dir / "tests" / "difftest" / "impls.c"
  let lean ← getLeanInstall
  buildO (pkg.buildDir / "difftest" / "impls.o") src
    (#["-I", lean.includeDir.toString] ++ lean.ccFlags) #["-O2", "-Wall", "-Werror"] lean.cc
    -- The toolchain, whose `lean.h` the object inlines, is part of its trace.
    getLeanTrace

/-- A binding whose implementation is wrong, which the difftest must catch. -/
lean_lib DifftestFixtures where
  srcDir := "tests"
  globs := #[.submodules `DifftestFixtures]

/-- The difftest of the test bindings: every scalar one agrees with its prototype. -/
lean_exe verified_extern_difftest_test where
  srcDir := "tests"
  root := `DifftestMain
  moreLinkObjs := #[difftest_impls]

/-- The difftest of the wrong binding: it must report the disagreement. -/
lean_exe verified_extern_difftest_wrong where
  srcDir := "tests"
  root := `DifftestWrongMain
  moreLinkObjs := #[difftest_impls]
