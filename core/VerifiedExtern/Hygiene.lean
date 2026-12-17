/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import Init

/-!
# Extern-name hygiene

The symbol of a verified extern is written verbatim into the C file that Lean's compiler emits for
every caller, and is defined by the backend's object. `symbolProblem? s` is `none` when `s` is
acceptable (PLAN.md, *The attribute*):
- a C identifier: `[A-Za-z_][A-Za-z0-9_]*`, not a keyword of C17 or a GNU keyword;
- not reserved by C17 7.1.3: no leading underscore (reserved at file scope, which covers `__x` and
  `_X`);
- not a name that Lean generates or its runtime defines: `main` and `run_main` (EmitC's entry
  points), and the prefixes `lean_` and `LEAN_` (the runtime and its macros), `l_` and `lp_`
  (mangled declarations), `initialize_`, `runtime_initialize_` and `meta_initialize_` (module
  initialisers) and `asm_extern_` (`asm_extern`'s generated symbols, which only the backend that
  owns that prefix may use);
- not a macro of the standard headers that EmitC's output includes (`bool`, `NULL`, `assert`, …),
  and not ending in `_t` (reserved by POSIX for types, as `uint64_t` is).

Uniqueness in the package is checked by the attribute against the symbols it has recorded.
-/

public section

namespace VerifiedExtern.Hygiene

/-- The keywords of C17 (6.4.1), and the GNU keywords without a leading underscore. -/
def cKeywords : List String :=
  ["auto", "break", "case", "char", "const", "continue", "default", "do", "double", "else", "enum",
   "extern", "float", "for", "goto", "if", "inline", "int", "long", "register", "restrict",
   "return", "short", "signed", "sizeof", "static", "struct", "switch", "typedef", "union",
   "unsigned", "void", "volatile", "while", "asm", "typeof"]

/-- Prefixes of names that Lean's compiler generates, its runtime defines, or `asm_extern`
generates. -/
def reservedPrefixes : List String :=
  ["lean_", "LEAN_", "l_", "lp_", "initialize_", "runtime_initialize_", "meta_initialize_",
   "asm_extern_"]

/-- Names that Lean's compiler generates in full, and macros of the standard headers that the C
it emits includes (`<stdbool.h>`, `<stddef.h>`, `<stdint.h>`, `<assert.h>`, `<stdalign.h>`,
`<stdnoreturn.h>`, `<complex.h>`, `<errno.h>`, `<stdio.h>`). -/
def reservedNames : List String :=
  ["main", "run_main", "bool", "true", "false", "NULL", "offsetof", "static_assert", "alignas",
   "alignof", "noreturn", "complex", "imaginary", "I", "assert", "errno", "EOF", "stdin",
   "stdout", "stderr"]

/-- `Char.isAlpha` and `Char.isAlphanum` are ASCII-only. -/
def isIdStart (c : Char) : Bool := c.isAlpha || c == '_'
def isIdRest (c : Char) : Bool := c.isAlphanum || c == '_'

/-- Why `s` is not an acceptable extern symbol, or `none`. `owned` is a reserved prefix that the
asking backend owns (`Backend.ownedPrefix`), which it may use. -/
def symbolProblem? (s : String) (owned : Option String := none) : Option String :=
  match s.toList with
  | [] => some "it is empty"
  | c :: cs =>
    if !isIdStart c || !cs.all isIdRest then
      some "it is not a C identifier ([A-Za-z_][A-Za-z0-9_]*)"
    else if c == '_' then
      some "it begins with an underscore, which C17 7.1.3 reserves at file scope"
    else if cKeywords.contains s then
      some "it is a C keyword"
    else if reservedNames.contains s then
      some "Lean's compiler generates it, or a standard header defines it"
    else if s.endsWith "_t" then
      some "names ending in `_t` are reserved by POSIX"
    else match reservedPrefixes.find? (fun p => s.startsWith p && owned != some p) with
      | some p => some s!"names beginning with `{p}` are Lean's or asm_extern's"
      | none => none

end VerifiedExtern.Hygiene
