/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExtern.Hygiene

open VerifiedExtern.Hygiene

/-- With the C backend's prefix. -/
def p (s : String) : Option String := symbolProblem? s "vx_"

#guard p "vx_fnv1a" == none
#guard p "vx_a1_B2" == none
-- The backend's own prefix, and something after it.
#guard (p "fnv1a").isSome
#guard (p "vx_").isSome
#guard (p "asm_extern_foo").isSome
#guard symbolProblem? "asm_extern_foo" "asm_extern_" == none
#guard (symbolProblem? "vx_foo" "asm_extern_").isSome
#guard (symbolProblem? "my_foo" "my_").isSome
-- C identifiers.
#guard (p "").isSome
#guard (p "vx_a-b").isSome
#guard (p "vx_a b").isSome
#guard (p "vx_café").isSome
#guard (p " vx_a").isSome
-- Reserved by C17, POSIX, the headers and Lean.
#guard (p "_vx_foo").isSome
#guard (p "vx_size_t").isSome
#guard (p "main").isSome
#guard (p "lean_inc").isSome
#guard (p "UINT64_MAX").isSome
#guard isCIdent "vx_a1" && !isCIdent "1a" && !isCIdent "a b" && !isCIdent ""
