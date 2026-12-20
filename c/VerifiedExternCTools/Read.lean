/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Common

/-!
# `verified_extern_c_read`: the reader with the C backend's validators (`cValidators`)

`verified_extern_c_read [--min-level clang|lvcc] [--setup <setup.json>] <module>...`, as core's
reader (`VerifiedExtern.Reader.main`). The `verified_extern.o` facet runs it on its module, with the
exact artifacts Lake fetched (`--setup`), before it compiles anything.
-/

def main (args : List String) : IO UInt32 :=
  VerifiedExtern.Reader.main VerifiedExternC.cValidators args
