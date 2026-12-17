/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

/-!
# STAND-IN for `lean-c-frontend` milestone 16 (`include_c`)

**Not for merging.** Decision 9 (a): the C backend is built ahead of its producers against
stand-ins shaped like their planned interfaces; each is replaced by the real one when it is
published (STATUS.md, *Waiting on*), and this module is deleted.

The real `include_c "f.c"` (and `inline_c`, for a unit written in the module) elaborates the file to
a C AST, recorded in the module, with the expected header record of every file it read. This
stand-in records only the unit's own bytes (`include_str`): the facet compiles exactly those bytes,
but the headers they include are read from the disk at compile time, unpinned.
-/

public section

namespace LeanCFrontend

/-- A C unit (a C translation unit), given by `include_c` or `inline_c`: its file name (as given to
`include_c`; empty for `inline_c`), its source bytes as recorded when the module was elaborated, and
whether it is inline (`inline_c`), in which case there is no file to compare it with. -/
structure CUnit where
  file : String
  source : String
  inline : Bool

/-- `include_c "f.c"`: the C unit `f.c`, relative to the module's directory, with its bytes as they
are when the module is elaborated. -/
macro "include_c " s:str : term => `(LeanCFrontend.CUnit.mk $s (include_str $s) false)

/-- `inline_c r#"…"#`: the C unit whose source is the string literal itself (any string literal; a
raw string is the expected use). Its quoted includes resolve relative to the module's source
directory. -/
macro "inline_c " s:str : term => `(LeanCFrontend.CUnit.mk "" $s true)

end LeanCFrontend
