/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExtern.Hygiene

open VerifiedExtern.Hygiene

#guard symbolProblem? "vx_fnv1a" == none
#guard symbolProblem? "fnv1a" == none
#guard symbolProblem? "a1_B2" == none
#guard (symbolProblem? "").isSome
#guard (symbolProblem? "1abc").isSome
#guard (symbolProblem? "a-b").isSome
#guard (symbolProblem? "a b").isSome
#guard (symbolProblem? "café").isSome
#guard (symbolProblem? "_foo").isSome
#guard (symbolProblem? "__foo").isSome
#guard (symbolProblem? "_Foo").isSome
#guard (symbolProblem? "int").isSome
#guard (symbolProblem? "typeof").isSome
#guard (symbolProblem? "main").isSome
#guard (symbolProblem? "lean_inc").isSome
#guard (symbolProblem? "l_Foo_bar").isSome
#guard (symbolProblem? "lp_pkg_Foo").isSome
#guard (symbolProblem? "initialize_Foo").isSome
#guard (symbolProblem? "asm_extern_foo").isSome
-- Prefixes match exactly: these are user names.
#guard symbolProblem? "leaner" == none
#guard symbolProblem? "lfoo" == none
#guard (symbolProblem? "run_main").isSome
#guard (symbolProblem? "runtime_initialize_Foo").isSome
#guard (symbolProblem? "meta_initialize_Foo").isSome
#guard (symbolProblem? "LEAN_EXPORT").isSome
#guard (symbolProblem? "bool").isSome
#guard (symbolProblem? "NULL").isSome
#guard (symbolProblem? "my_t").isSome
-- A backend may use the reserved prefix it owns, and only that one.
#guard symbolProblem? "asm_extern_foo" (owned := some "asm_extern_") == none
#guard (symbolProblem? "lean_foo" (owned := some "asm_extern_")).isSome
