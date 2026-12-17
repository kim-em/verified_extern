# What verified_extern trusts

A draft for review (PLAN.md, *The trust story*). It lists what exists so far: milestone 0 and the
backend-independent part of `core`. The C backend's entries are added with it.

## Not trusted

- **Specs and their proofs.** Lean's kernel checks them. The attribute requires the standard three
  axioms and that kernel checking is on, and the reader checks the axioms again. Neither can tell
  whether an imported `.olean` was produced with kernel checking off (`debug.skipKernelTC` in an
  earlier module). That is the replay's job: it re-runs the kernel on each certificate's closure
  in a fresh process. Until the replay driver exists, an object-built extern trusts the
  `.olean` files it was built from.
- **`lean-cc` and `normalise.sh`, in milestone 0.** The proof (`phase0/Phase0/Mix.lean`) is about
  the normalised assembly itself, read by `include_asm`. Whatever produced that file, the image
  check compares the linked bytes with the proved program. A wrong export step gives a failed proof
  or a failed check, never a wrong guarantee.
- **The test backend** (`core/tests/VerifiedExternTests/TestBackend.lean`). No library module
  registers it. Its id is not one the reader is given outside the tests.

## Trusted: this repository

These could wrongly accept.

- **The attribute** (`core/VerifiedExtern/Attr.lean`), for:
  - the shared checks: the prototype, the spec's kind and axioms, the absence of compiler overrides,
    symbol hygiene and uniqueness, the platform premise, and the ownership check against what the
    backend reports;
  - registering exactly the backend's symbol as `@[extern]`;
  - recording the manifest.
- **The backend registry** (`core/VerifiedExtern/Backend.lean`). A backend is trusted code: the
  attribute believes its `Response` (the symbol, the stated ownership list, the manifest fields).
  Any module can register a backend for a head constant that has none; the registration is
  recorded in that module's artifact (`verified_extern_backend`), with a token (a hash of the
  module's source and of the declarations it imports from outside the toolchain), and both the attribute and the reader use a backend only where the imported
  artifact records it; the attribute also requires the callback's token to match, so a callback
  from another build of the module is refused unless it was built from the same source and
  visible dependencies (a change only in a dependency's non-exposed body or compiled code is not
  seen). The defence against a wrong
  backend is in the reader and the image check. The manifest records `Backend.id`, and a reader accepts a manifest
  only if it has that backend's validator, which re-derives the binding from the spec's statement.
  Only the known backends' facets produce objects for verified symbols.
- **IR-signature classification** (`core/VerifiedExtern/Signature.lean`):
  - the map from impure-phase types to `Own`;
  - `Sig.cPrototype`, which mirrors EmitC's `emitFnDeclAux` at `leanprover/lean4:v4.37.0`. CI
    checks the tests' prototypes against EmitC's output (`scripts/check-emitc-prototypes.sh`),
    but that is a test, not a proof.
- **The reader** (`core/VerifiedExternTools/Reader.lean`) and each backend's validator. The reader
  imports the compiled modules and re-checks every manifest of the imported closure against the
  final environment:
  - the extern entry;
  - overrides, including `@[csimp]` read from the modules' stored entries, and `@[macro_inline]`;
  - the spec, through the validator;
  - the final IR signature and C prototype;
  - symbol clashes with any `standard` or `inline` extern or `export`.

  It runs no initializer of the modules it reads. A `@[local csimp]` lemma leaves no entry, but
  `@[csimp]` accepts only theorems stated syntactically as `@f = @g`, so the reader refuses every
  theorem of that form for a verified declaration or its prototype (other than the pair itself,
  such as the equation lemma). That pair is not refused, so a caller compiled under a local
  `csimp` with `X = P` runs the prototype instead of the foreign code: the value is the
  reference's, but the guarantee does not say that the foreign code runs. `@[macro_inline]` is
  global and same-module only, so it is recorded. The toolchain's modules, exempt from the symbol audit, are recognised by their
  `.olean` under the sysroot, not by name.
- **Extern-name hygiene** (`core/VerifiedExtern/Hygiene.lean`): the verified prefixes (`vx_`,
  `asm_extern_`), each owned by one backend, which no ordinary extern, export or inline pattern
  outside the toolchain may use, and the lists of C keywords and of the names that Lean and its
  runtime generate.

## Trusted: Lean

- **The compiler's signature.** The attribute classifies the signature that `compileDecls` gives
  `f` in a scratch environment where `f` is already the extern. It trusts that the real
  compilation gives the same one; the reader checks the final signature.
- **The extern registration.** It trusts that an `@[extern "sym"]` (`standard all`) declaration
  makes every compiled call of `f` a call of the C symbol `sym`, with the IR signature's types and
  borrow flags, and that EmitC declares `sym` as `Sig.cPrototype` says.
- **The kernel and `collectAxioms`.**

## Trusted: milestone 0 (`asm_extern`)

Everything on `asm_extern`'s own trust list at the pinned commit (`d071f4c`): `include_asm`'s
reading of the file, Kraken's x86-64 model, the emitter, the object check (with LLVM 15's
disassembler and GNU `as`), the image check and replay, `lld` and the dynamic loader.

## Waiting for the C backend

The plan's further entries: the freeze check and the code that reads the frozen literal from a
compiled module, the `verified_extern.o` facet, the merged image check and replay drivers.

The C backend has two compilers, and `lvcc` two stages (PLAN.md, *Compilers and guarantee levels*, decision 11), with one proof
(`LeanCImplements`, in `lean-verified-c-compiler`'s C semantics) and different trusted bases:

| Trusted | `clang` | `lvcc`, object-built (milestone 1b) | `lvcc`, image-checked (milestone 8) |
|---|---|---|---|
| clang at the pinned flags, on a program the proof shows free of undefined behaviour | yes | no (`compile_refines`) | no |
| the C semantics agreeing with clang's x86-64 target (sizes, alignment, implementation-defined behaviour) | yes | no (`compile_refines`) | no (`toImage`) |
| clang reading the program the frontend elaborated; the frontend's elaboration | yes | no (`lean-cc` compiles the elaborated AST) | no (`toImage`) |
| `lean.h`'s inline functions, as compiled into the unit | by clang | no (proved, compiled by `lean-cc`) | no |
| `lean-verified-c-compiler`'s trusted base | no compiler theorem used | yes | yes |
| the link, the loader and the Lean runtime's interaction with the unit | yes | yes | no (`toImage`, the startup proof); `lld` and the loader per that trusted base |
| the premises of `CImplements.toImage` that this repository cannot establish | not applicable | not applicable | yes, listed with the C backend |

The manifest records each symbol's level, and the reader can require a minimum level for a
target, so a `clang` unit cannot pass for an `lvcc` one.

## The audits

The gate for the ground rules is the semantic audit (`scripts/AxiomAudit.lean`): every declaration
of the built modules has only the standard axioms, no `implemented_by` other than Lean's own
`ctorIdx` of an inductive type, and only extern entries with the prefixes of the backends whose
readers run on the same modules. It trusts Lean's `collectAxioms` and the
`.olean` files it imports. `scripts/audit.sh` is a textual pre-check and is not relied on.
