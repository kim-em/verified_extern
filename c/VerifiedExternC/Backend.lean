/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExtern
import VerifiedExternC.Statement
import StandIn.LeanFFI

/-!
# The C backend

`@[verified_extern spec]` with
`spec : LeanFFI.LeanCImplements [u] "vx_f" (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f)` binds
`f` to the symbol `vx_f` of the C unit `u` (lean-c-frontend's `include_c` or `inline_c`). The
backend's checks, on top of the shared ones (`VerifiedExtern.Attr`):
- the statement decodes (`Statement.decode`): one C unit, a literal symbol, a spec
  `LeanFnSpec.of sig f` with a literal signature `sig`;
- `f`'s IR signature is all scalars (milestone 1; objects are milestones 2–4);
- `sig` is `f`'s Lean type, and the statement is about `f` (`Statement.checkDecl`);
- its unit is declared in `f`'s own module (`Statement.foreignUnit?`);
- the compiler is `clang` (the default) or `lvcc` (milestone 1b, *object-built*).

The manifest records the unit's constant, logical name, manifest and identity hash, and the
compiler. The `verified_extern.o` facet (`c/lakefile.lean`) checks the unit's record against its
manifest and the disk, compiles the unit's bytes with clang in the pinned environment the manifest
gives, or, for `lvcc`, with the pinned `lean-cc`, and checks its AST record.

This file is not a `module`: it imports the statement's definitions (`StandIn.LeanFFI` today,
lean-ffi-proofs' `c` package once published), which are not modules, for the registration
(`verified_extern_backend … for LeanFFI.LeanCImplements` resolves its head). The decoder
(`VerifiedExternC.Statement`) is a `module` and names them instead.
-/

open Lean Meta VerifiedExtern

namespace VerifiedExternC

def backend : Backend where
  id := `VerifiedExternC.c
  name := "c"
  head := ``LeanFFI.LeanCImplements
  module := `VerifiedExternC.Backend
  token := ""
  symbolPrefix := symbolPrefix
  compilers := [`clang, `lvcc]
  check req := do
    let s ← Statement.decode req.stmt
    if let .error e := scalarOnly req.sig then throwError "c backend: {e}"
    if let some e ← s.checkDecl req.decl then throwError "c backend: {e}"
    if let some u := s.foreignUnit? (← getEnv) req.decl then
      throwError "c backend: the unit `{u}` is declared in another module; milestone 1's units \
        must be declared in the binding's own module"
    let compiler := req.compiler?.getD `clang
    unless compiler == `clang || compiler == `lvcc do
      throwError "c backend: unknown compiler `{compiler}`"
    return { symbol := s.symbol, compiler? := some compiler, fields := s.fields }

verified_extern_backend VerifiedExternC.c for LeanFFI.LeanCImplements

initialize registerBackend { backend with token := VerifiedExternC.c.registrationToken }

end VerifiedExternC
