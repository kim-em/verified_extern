# verified_extern: binding proved implementations to Lean declarations

## Goal

Provide `@[verified_extern spec]`: an attribute that binds a Lean
declaration to a foreign implementation that is proved to compute it, and
a Lake build that compiles exactly the proved implementation and checks
the linked image.

```lean
def fnv1a.prototype (b : @& ByteArray) (h : UInt64) : UInt64 := b.data.foldl fnvStep h
def fnv1a.unit : CUnit := include_c "fnv1a.c"
theorem fnv1a.spec : LeanCImplements [fnv1a.unit] "vx_fnv1a" (LeanFnSpec.of fnv1a.prototype) := by
  c_exec using loop "for" (...)
@[verified_extern fnv1a.spec] def ByteArray.fnv1a := fnv1a.prototype
```

On success the declaration is `@[extern "vx_fnv1a"]`. The kernel sees
`fnv1a = fnv1a.prototype`; compiled code calls the object that `lean-cc`
made from the proved AST.

There are two backends, chosen by the spec's head:
- **C:** `LeanFFI.LeanCImplements` (from `lean-ffi-proofs`), compiled by
  `lean-cc`;
- **assembly:** `AsmExtern.Implements` (from `asm_extern`), assembled and
  checked as `asm_extern` does today.

This is the only layer that reads Lean's IR. It connects the explicit
ownership list of a `lean-ffi-proofs` statement to the calls Lean's
compiler actually makes.

## Components

| Package | Depends on | Provides |
|---|---|---|
| `core` (library `VerifiedExtern`) | `lean-ffi-proofs/core` | the attribute and its backend registry, IR-signature reading and classification, the manifest, `#extern_info`, the command form, the difftest generator |
| `c` (library `VerifiedExtern.C`) | `core`, `lean-ffi-proofs/c` | the C backend: the freeze check, the `verified_extern.o` facet, the merged image check and replay |

The assembly backend registers from `asm_extern`, which requires `core`
(decision Q-C, *Relationship with asm_extern*). Names are proposals.

Labels such as Q-C or Q-G name the design questions that were settled
when the four-repository split (`lean-c-frontend`,
`lean-verified-c-compiler`, `lean-ffi-proofs`, `verified_extern`) was
approved; the text here states each answer.

## Ground rules

As in `lean-ffi-proofs`' PLAN.md: Apache-2.0 with `LICENSE` and `NOTICE`
("Lean FRO, LLC"), the same file header, the same sources and the same
exclusion of verified C compilers and formal C semantics, Lean core and
`Std` only (no Mathlib), the shared toolchain pin (now
`leanprover/lean4:v4.37.0`), no `sorry`/`axiom`/project `@[extern]` in
anything a guarantee depends on, CI from the first commit, and the same
working practice. Changes to this `PLAN.md` and `docs/TRUST.md` wait for
the human.

**Kraken pins.** `asm_extern` and `lean-verified-c-compiler` each pin a
Kraken commit, and one Lake build has one Kraken. A package that uses
both backends needs the two pins to agree. Users of one backend are not
affected, because `c` does not require `asm_extern` (Q-C). When a
package first uses both backends, `asm_extern` moves to
`lean-verified-c-compiler`'s Kraken pin. Until then nothing is needed.

## The attribute

`@[verified_extern spec] def f := f.prototype`, and the command form
`verified_extern def f ... implemented_by include_c "f.c" at "sym" proof
by ...`, which writes the same declarations.

Checks, shared by both backends (asm_extern's `Attr.lean` checks, with
the C additions):
- `spec` is a theorem whose type's head is a registered backend's
  statement, and whose axioms are the standard three only.
- `f` is defined as its prototype, definitionally. `opaque` externs are
  migrated to `def f := f.prototype` (decision Q-G a).
- No `@[implemented_by]`, `@[extern]`, `@[export]` or `@[csimp]` on `f`
  or its prototype, now or in a later module (the reader re-checks).
- Extern-name hygiene: the symbol is a C identifier, not reserved, not a
  Lean-generated name, and unique in the package.
- The backend's own checks (*The C backend*).
- It records a manifest entry (*Manifest*), and marks `f` as
  `@[extern "sym"]`.

`@[asm_extern spec]` stays as an alias (decision Q-D a).

**The backend registry.** An environment extension maps a statement's
head constant to a backend: its checks, its manifest fields, and its
facet. `core` knows no backend. This lets each backend live in the
package that owns its dependencies.

**`#extern_info f`** prints the symbol, backend, signature and ownership,
C prototype, spec, inputs and their hashes, and the build level the build
directories show, as `#asm_extern_info` does.

## IR signatures

- **Classification.** From the IR declaration Lean's compiler produces
  for `f`: each parameter's IR type and `borrow` flag, and the result
  type. Extern parameters are owned unless written `@&` (borrow inference
  skips externs). Each parameter becomes an `Own` (`scalar`, `borrowed`,
  `owned`, `erased`), and the result `scalar` or `owned`.
- **The ownership check.** The spec's ownership list (`LeanFnSpec.own`)
  must equal the classification. This is what makes `RCBalanced` in the
  proof the discipline that the real call site follows.
- **The C prototype check.** The function type of `sym` in the frozen AST
  must be ABI-identical to the declaration EmitC writes for `f`, from the
  same IR types.
- **The ownership lint** (a warning, not soundness). A parameter whose
  AST typedef name is `b_lean_obj_arg` against an owned Lean parameter,
  or `lean_obj_arg` against `@&`, is reported. It reads the frontend's
  stable typedef-name field.
- **The reader.** Classification runs in the attribute and again in a
  reader over the compiled modules, against the final IR signature, as
  `asm_extern`'s reader does. A disagreement fails the build.

## Freeze, manifest and build

- **The freeze.** The spec's `units` are constants defined by
  `include_c` literals. The attribute checks that each is a closed
  literal (the kernel confirms the value) and records its AST hash and
  its header record. The AST proved is the AST compiled; nothing is
  re-elaborated. The header record hashes host headers too (glibc's,
  which `lean.h` reaches); on a host whose headers differ, rebuilding the
  module that uses `include_c` fails with an error naming the file.
- **The manifest** per declaration: symbol, backend, ownership list, C
  prototype, unit constants, AST hashes, header records, and the spec's
  name.
- **The supported configuration**, checked once per library as
  `asm_extern` checks it: the C backend of Lean, an x86-64 Linux target,
  no compiler-affecting environment variables, and C and link flags in an
  allowlist. `-DNDEBUG` is required for C externs.
- **The `verified_extern.o` facet.** For each module with C entries, a
  reader executable imports the module, reads each unit's literal, and
  calls `lean-cc`'s compile-a-frozen-AST API
  (`lean-verified-c-compiler` milestone 14), which returns the object,
  its unit record and the AST hash. The hash must match the manifest.
  The objects join the library's native facets. Nothing is cached across
  builds as evidence.
- **Build levels**, as in asm_extern: *object-built* (`lake build`),
  *image-checked*, *replay-checked*.

## Merged image check and replay

- **`lake run verified_extern_imagecheck <target>`** performs the link
  itself (as Lake would, with `lld` and the toolchain's sysroot), then
  checks:
  - for C units: `lean-cc`'s standalone image check against their unit
    records;
  - for assembly routines: `asm_extern`'s routine checks;
  - for both: each caller object is a deterministic recompilation of its
    module's C file, and every reference to a verified symbol comes from
    a checked caller.

  It writes the checked image and `image.json`. Ship that copy.
- **`lake run verified_extern_replay --image <target>`** re-runs Lean's
  kernel on each certificate's closure, including the `VerifiedCCSpec`
  and `lean-ffi-proofs` definitions it mentions, in a fresh process per
  module, and checks the axioms again.

## Difftest

`asm_extern`'s generator calls a symbol against its compiled prototype
on generated inputs. Extended here:
- object arguments of every supported type, built by Lean code, the
  runtime and compaction;
- results compared with `==` against the prototype's;
- after each call, an RC check: owned arguments released once, borrowed
  arguments unchanged, the result exclusive when the spec says so, and
  no leak, in a counting build of the runtime.

The same harness runs for both backends.

## Relationship with asm_extern (decision Q-C)

`asm_extern` already has an attribute, a reader, facets, an image check,
replay and a difftest.

**Decided: the attribute and its backend registry live here.**
`asm_extern` requires `verified_extern/core` and registers `Implements`
as one backend, next to the C backend (`LeanCImplements`);
`@[asm_extern]` becomes an alias. Its facets and checks stay in
`asm_extern`, called through the registry. C users never require
`asm_extern`, its Kraken pin, GNU `as` or LLVM 15. `asm_extern` keeps
working unchanged until it opts in.

Rejected: putting the attribute in `asm_extern`, with this repository
as its C backend, or wrapping `asm_extern`'s attribute without a shared
registry. Both would make every C user take `asm_extern`'s dependencies
and Kraken pin, and the second leaves two attributes to keep in step.

The shared Lean-side model (heap, `LeanRepr`, RC, contracts) is
`lean-ffi-proofs/core`, which `asm_extern` requires.

## The trust story

What this repository adds to the trusted base, listed in `docs/TRUST.md`:
- the attribute, the reader, the facet, the image check driver and the
  replay driver, which could wrongly accept;
- the code that reads the frozen literal from a compiled module;
- Lean's compiler: which calls of `f` become calls of `sym`, the IR
  signature, and EmitC's prototype;
- `lld` and the dynamic loader, as in `asm_extern`'s and
  `lean-verified-c-compiler`'s trust lists.

The informal guarantee, for an image-checked build: *this extern's C
implementation is proved to compute its Lean definition under Lean's
calling convention and its reference-counting discipline, and
`lean-cc`'s correctness theorem carries that proof to the bytes linked
into the executable*, modulo the components above, `lean-ffi-proofs`'
trusted definitions and `lean-verified-c-compiler`'s trusted base.

## Coordination

- **Producers:** `lean-ffi-proofs` (`core`, `c`),
  `lean-verified-c-compiler` (milestone 14: the compile-AST API, the
  standalone image check, `lean-cc` as Lake's compiler; milestone 6),
  `lean-c-frontend` (milestone 16), and `asm_extern` (its backend, per
  Q-C).
- Requests follow the companion plans' *Coordination* rules, titled
  `[from verified_extern] ...`.
- **Expected dependencies.** The companion plans' dependency table has
  this row for the work this repository consumes:

  | Consumer milestone | Needs |
  |---|---|
  | `lean-verified-c-compiler` 14 | `lean-c-frontend` 16 |

## Milestones

0. **Phase 0: lean-cc into asm_extern.** One scalar C function compiled
   by `lean-cc -S`, read by `include_asm`, and proved with `asm_exec`, as
   asm_extern's SipHash example does with clang's output. Needs nothing
   new; it tests whether `lean-cc`'s output passes `include_asm`'s filter
   and profile. Exit: it builds, passes `asm_extern`'s image check, and
   CI regenerates the assembly byte-identically. Its proof breaks when
   `lean-cc`'s code generation changes, which is expected.
1. **The attribute and the C backend, scalars** (phase 1).
   - `core`: the attribute, registry, checks, manifest, command form,
     `#extern_info`, classification for scalar signatures, the reader.
   - `c`: the freeze check, the facet, the merged image check (C units
     only), replay.
   - Difftest for scalar signatures.
   - Needs: `lean-ffi-proofs` milestone 1; `lean-verified-c-compiler`
     milestone 6 (PIE; Lake links PIE) and milestone 14's compile-AST API
     and standalone image check; `lean-c-frontend` milestone 16.
   - Exit: SipHash-1-3 and FNV-1a on a word, in C, bound to Lean
     declarations, image-checked and replayed; difftest with zero
     disagreements; a fixture for each check that must fail (wrong
     prototype, a non-standard axiom, an override in a later module, a
     mismatched symbol, a tampered object) fails the build.
2. **Borrowed objects** (phase 2). `borrowed` classification, the
   ownership check, the typedef lint, difftest on object arguments.
   Exit: FNV1a and Utf8Hash in C, bound and image-checked; the lint
   fires on a planted `b_lean_obj_arg`/owned mismatch.
3. **Object results** (phase 3). Owned results; difftest result
   comparison and the RC check in a counting runtime. Exit: the
   `lean-ffi-proofs` milestone-3 examples bound, image-checked and
   difftested.
4. **Owned arguments** (phase 4). Owned classification and the full
   ownership check. Exit: `xorInto` bound, difftested with the RC check,
   and benchmarked against the compiled prototype on large arrays,
   showing the in-place path.
5. **The assembly backend.** `asm_extern` registers its `Implements`
   through the registry (Q-C), with `@[asm_extern]` as an alias, and one
   image check accepts both kinds of objects in one image. `asm_extern`
   moves to `lean-verified-c-compiler`'s Kraken pin (*Ground rules*). Exit: one executable with an assembly extern and a C extern,
   image-checked and replayed; `asm_extern`'s test suite passes
   unchanged.
6. **Shared objects and threads** (phase 5). Externs in shared libraries
   for `precompileModules` (needs `lean-verified-c-compiler` milestone
   6's PIC); signatures with closures and thunks. Exit: a
   `precompileModules` package with a C extern, image-checked as a
   shared library.

## Definition of done

- Milestones 0–6 complete with their exit criteria.
- `docs/TRUST.md` and `README.md` (how to write, prove, bind, build,
  check and ship an extern) are complete.
