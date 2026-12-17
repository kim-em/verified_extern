# What verified_extern trusts

A draft for review (PLAN.md, *The trust story*). It lists what exists so far: milestone 0 and the
backend-independent part of `core`. The C backend's entries are added with it.

## Not trusted

- **Specs and their proofs.** Lean's kernel checks them. The attribute requires the standard three
  axioms and that kernel checking is on, and the reader checks the axioms again.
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
  Any module can register a backend for a head constant that has none. The defence is in the
  reader and the image check: the manifest records `Backend.id`, the reader accepts only the ids
  it is given, and only the known backends' facets produce objects for verified symbols.
- **IR-signature classification** (`core/VerifiedExtern/Signature.lean`):
  - the map from impure-phase types to `Own`;
  - `Sig.cPrototype`, which mirrors EmitC's `emitFnDeclAux` at `leanprover/lean4:v4.37.0`. CI
    checks the tests' prototypes against EmitC's output (`scripts/check-emitc-prototypes.sh`),
    but that is a test, not a proof.
- **The reader** (`core/VerifiedExternTools/Read.lean`). It imports the compiled modules and
  re-checks each manifest against the final environment: the extern entry, overrides (including
  `@[csimp]`, read from the modules' stored entries), the spec, the final IR signature and C
  prototype, and symbol clashes with any `extern` or `export`. It runs no initializer of the
  modules it reads.
- **Extern-name hygiene** (`core/VerifiedExtern/Hygiene.lean`): the list of C keywords and of the
  names that Lean, its runtime and `asm_extern` generate.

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
compiled module, the `verified_extern.o` facet, the merged image check and replay drivers, and
which premises of `CImplements.toImage` this repository establishes and which stay assumptions
(PLAN PR #1).
