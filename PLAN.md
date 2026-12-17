# verified_extern: binding proved implementations to Lean declarations

## Goal

Provide `@[verified_extern spec]`: an attribute that binds a Lean
declaration to a foreign implementation that is proved to compute it. A
native Lake build with the backend's facet wired in (`verified_extern.o`
for C, `asm_extern.o` for assembly) compiles exactly the proved
implementation. A build of Lean artifacts only, or one with the facet
missing, does not run the facet, and a static archive does not
establish final symbol resolution, so none of them is evidence that the
image is what was proved (*The `verified_extern.o` facet*).
A separate
image-check command then relinks, checks the linked image and writes the
copy to ship; an ordinary `lake build` executable is only object-built
(*Build levels*).

```lean
def fnv1a.prototype (b : @& ByteArray) (h : UInt64) : UInt64 := b.data.foldl fnvStep h
def fnv1a.src := include_c "fnv1a.c" using "c/M.json"  -- the frozen AST, systemFiles, record, locator
def fnv1a.units : FrozenUnits := .ofFrozen [fnv1a.src]   -- intake, checked by the kernel
def fnv1a.sig : LeanSig := [.borrowed .boxed, .scalar .u64] ⟶ .scalar .u64
theorem fnv1a.spec :
    LeanCImplementsAll fnv1a.units cfg Inv "vx_fnv1a"
      (LeanFnSpec.of fnv1a.sig fnv1a.prototype) [] [] := by
  c_exec using loop "for" (...)
@[verified_extern fnv1a.spec] def ByteArray.fnv1a := fnv1a.prototype
```

On success the declaration is `@[extern "vx_fnv1a"]`. The kernel sees
`fnv1a = fnv1a.prototype`; compiled code calls the object compiled from
the proved C unit. The proof is about the C, in the C semantics of
`lean-verified-c-compiler`. Which compiler builds the object is a
separate choice with two guarantee levels (*Compilers and guarantee
levels*): clang by default, which the build trusts, or `lean-cc`, whose
correctness theorem carries the proof to the linked bytes. The proof is
the same for both.

There are two backends, chosen by the spec's head:
- **C:** `LeanFFI.LeanCImplementsAll` (from `lean-ffi-proofs`: the
  area-quantified form of its `LeanCImplements` predicate), or from
  milestone 7 its concurrent counterpart, the only forms the attribute
  accepts, compiled by clang or `lean-cc`;
- **assembly:** `AsmExtern.Implements` (from `asm_extern`), assembled and
  checked as `asm_extern` does today.

This is the only layer that reads Lean's IR. It connects the explicit
ownership list of a `lean-ffi-proofs` statement to the calls Lean's
compiler actually makes.

## Components

| Package | Depends on | Provides |
|---|---|---|
| `core/` (Lake package `verified_extern_core`, library `VerifiedExtern`) | `lean-ffi-proofs/core` | the attribute and its backend registry, IR-signature reading and classification, the manifest, `#extern_info`, the command form, the difftest generator |
| `c/` (Lake package `verified_extern_c`, library `VerifiedExtern.C`) | `core`, `lean-ffi-proofs/c` | the C backend: the freeze check, the `verified_extern.o` facet, the merged image check and replay |

`core/` and `c/` are directories. Lake reuses packages by name, so each
package has a name distinct from `lean-ffi-proofs`' two.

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
`Std` only (no Mathlib), the shared toolchain pin, per workspace
(phase 0 stays on `leanprover/lean4:v4.37.0`; the C-enabled workspace
adopts the producers' `v4.38.0-rc1` as a milestone 1 prerequisite,
`core/lean-toolchain` included), no `sorry`/`axiom`/project `@[extern]` in
anything a guarantee depends on, CI from the first implementation
milestone (milestone 0) and green on `main` from then on, and the same
working practice. Changes to this `PLAN.md` and `docs/TRUST.md` wait for
the human.

**Kraken pins.** `asm_extern` and `lean-verified-c-compiler` each pin a
Kraken commit, and one Lake build has one Kraken. A package that uses
both backends needs the two pins to agree. Users of one backend are not
affected, because `c` does not require `asm_extern` (Q-C). When a
package first uses both backends, `asm_extern` moves to
`lean-verified-c-compiler`'s Kraken pin. Until then nothing is needed.
That pin must first contain the Kraken changes `asm_extern` relies on
through its own fork (for example `pcmpeqb` and `pmovmskb`). They reach
it through a request to `lean-verified-asm`, which owns the
`kim-em/kraken` fork, before milestone 5 moves the pin.

## The attribute

`@[verified_extern spec] def f := f.prototype`, and the command form
`verified_extern def f ... implemented_by include_c "f.c" using "c/M.json" at "sym" proof
by ...`, which writes the same declarations.

Checks, shared by both backends (asm_extern's `Attr.lean` checks, with
the C additions):
- `spec` is a theorem whose type's head is a registered backend's
  statement, and whose axioms are the standard three only.
- `f` is defined as its prototype, definitionally. `opaque` externs are
  migrated to `def f := f.prototype` (decision Q-G a).
- No `@[implemented_by]`, `@[extern]`, `@[export]` or `@[csimp]` on `f`
  or its prototype, now or in a later module (the reader re-checks).
  `attribute [local csimp]` leaves no record, so the reader refuses every
  declaration typed `@f = @g` or `@P = @g`, except `@f = @P` and
  `@P = @f` (Lean's equation lemma `f.eq_1` has that type). A local
  `csimp` with that pair makes callers run the prototype: the guarantee
  is about the values computed, not that the foreign code runs.
- Extern-name hygiene: the symbol is a C identifier, not reserved, not a
  Lean-generated name, and unique in the package.
- The backend's own checks (*The C backend*).
- It records a manifest entry (*Manifest*), and marks `f` as
  `@[extern "sym"]`.

`@[asm_extern spec]` stays as an alias (decision Q-D a).

**The bound spec.** The theorem must prove the prototype, not just some
function with the right ownership. For the C backend it has
`lean-ffi-proofs`' area-quantified form, `LeanCImplementsAll`: it is
checked before linking, when the image area does not exist yet, so it
holds for every admissible area, and the binder instantiates it with the
area it constructs from the linked image at the `lvcc` level (*The
trust story*; at `clang` it stays quantified, with the footprint's
admissibility a premise); `link` and
`transport` keep the quantifier. The attribute accepts that form and,
from milestone 7, the concurrent head that `lean-ffi-proofs` milestone
5 publishes next to it and this package's registry registers (over the
same `FrozenUnits`, symbol and spec; the registry lives in
`verified_extern/core`, which depends on `lean-ffi-proofs/core`, not the
reverse),
directly in place of the sequential one, and nothing else; a binding whose
certificate has the sequential head is sequential-only (*The trust
story*). The concurrent head's `link` and `transport` must lift its
interference and private-state guarantees to the combined units and the
common environment, keeping the area quantifier, so the image check
uses a concurrent composition result from `lean-ffi-proofs` milestone
5 (a `[from verified_extern]` request) for independently certified
modules; without it the concurrent guarantee needs a concurrent
certificate for the final linked units. For the C backend, its `LeanFnSpec`
must be `LeanFnSpec.of sig f.prototype` (lean-ffi-proofs, *The statement*),
whose ABI classification `sig : LeanSig` (the C argument list after
erasure, boxed and unboxed) is checked in two stages, as `asm_extern`
does (`checkLowering`): the attribute, which installs `@[extern]`
before Lean compiles the declaration, checks the preliminary lowering
under a temporary extern registration, and the reader checks it
definitively against EmitC's projection of the persisted final IR
signature: its parameter list with erased and void parameters dropped,
as `EmitC` drops them, and its result, so the certificate's result
classification (boxed or scalar, and which scalar) must match EmitC's
result type too; the erased entries are checked only in the
separate ownership classification,
or a spec proved to imply it, whose `Pre` holds for every list of
arguments that represent Lean values. It also needs lean-ffi-proofs'
coverage proof for the actual Lean signature, at the ABI: every
supported ABI argument tuple a Lean caller can pass, with its reachable
runtime heap, satisfies the bound theorem's entry predicates, `DecodesC`
included (block extent and pointer provenance), and the scalar
admission condition the producers state: every parameter has a legal
placement after the `callIn`'s operations (compiler #236), which the
binding's coverage proof discharges for live calls; the scalar
milestones require that proof, so this is not a ground for a
conditional binding. A logical domain is not
enough: Lean has one logical NaN, but the entry predicate must accept
every NaN encoding a caller can pass. So no value a caller can pass is
outside the domain (a small-only `Nat` is), and the
result's instance represents every output. The representation must
also be the one Lean actually uses at the final IR signature: the
canonical `LeanRepr` instances of `lean-ffi-proofs` (built in, or
derived from `ctorLayoutExt`), or an instance proved to agree with them,
as `asm_extern` requires for its calling-convention instance. A
nonstandard instance could be total and still read the caller's bytes
differently. Coverage is unconditional except for a conditional
binding (closure arguments, milestone 7): there it is relative to
explicit premises on both the entry heap (the closure reaches no
promise or `external` object, which the heap model cannot decode even
if the application never reads it) and the callback's behaviour (*The
trust story*), the attribute and reader check coverage relative to
exactly those premises, and the binding is marked conditional. The spec must also permit no process end other than those
`LeanFnSpec.of` permits (an out-of-memory end after a failed
allocation, a predicate on the call's trace, in the two shapes
`lean-ffi-proofs` permits: an allocator response returning null
followed by the extern's explicit out-of-memory panic, or an allocating
runtime contract's own distinct terminal response, Lean's
out-of-memory panic, inside a big-number call too (on the pinned
v4.38.0-rc1 runtime big numbers are `ByteArray`s and the primitives are
Lean code that allocates through Lean's allocator);
a panic with no failed allocation before it is not permitted). The attribute and the
reader both check all of this. The assembly backend keeps `asm_extern`'s own check, which
ties `Implements` to the prototype.

**Verified symbols are reserved.** Across the full set of linked modules,
no ordinary `@[extern]` or `@[export]` entry, no inline `@[extern]`
pattern, and no other `@[verified_extern]` may name a verified symbol.
An inline pattern is inserted into C, where preprocessing or aliases can
change which symbol it names, so matching its text is not enough.
Verified symbols use a reserved prefix, and in checked callers an inline
pattern may neither contain that prefix nor use the hazardous syntax
(preprocessor tokens, identifier pasting, aliases) that `asm_extern`'s
reader rejects.

**Every entry into the C units is admitted.** A frozen unit may define
no externally visible symbol other than its verified ones. Helpers have
internal linkage (`static`); hidden visibility is not enough, since
another object in the same link can still resolve a reference to a
hidden global. So an ordinary `@[extern]` cannot call into a unit
and change its state before a verified call. The image check rejects
a unit with any other global definition, hidden or not, and audits the
actual link inputs: no reference from outside a frozen unit resolves to
one of its non-admitted symbols. The reader audits every module, as `asm_extern`'s
reader does for its namespace. A downstream module that declares the
symbol with another signature fails the build.

**The backend registry.** An environment extension maps a statement's
head constant to a backend: its checks, its manifest fields, and its
facet. `core` knows no backend. Before dispatch, the attribute strips and
checks the platform premise `System.Platform.numBits = 64 → ...` that
`asm_extern` accepts on `USize` and `ISize` specs, so `@[asm_extern]`
stays a compatible alias. This lets each backend live in the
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
  or `lean_obj_arg` against `@&`, is reported. Both typedefs expand to
  `lean_object *`, so a bare `lean_object *` carries no ownership and is
  not linted. It reads the frontend's
  stable typedef-name field.
- **The reader.** Classification runs in the attribute and again in a
  reader over the compiled modules, against the final IR signature, as
  `asm_extern`'s reader does. A disagreement fails the build.

## Freeze, manifest and build

- **The freeze.** The frozen artifact and the theorem's units are kept
  apart: the theorem names a `FrozenUnits` (lean-ffi-proofs, *The
  statement*) that holds references to the `include_c` constants
  themselves (the AST, its `systemFiles` set, the complete role-tagged
  include-occurrence list that the compiler's first-exit intake reads,
  the observed record and the sidecar locator), not just (AST, `systemFiles`) pairs, so the reader
  recovers the exact metadata-bearing literal, and whose units are
  their checked intake result. The attribute checks that each frozen
  input is a closed literal (the kernel confirms the value), that the
  theorem's units are the `FrozenUnits`' checked intake result, and
  records the AST hash, the `systemFiles` set, the post-intake digest,
  the header record, and the sidecar locator, as kim-em/lean-c-frontend#200
  defines it (*The freeze*, which owns it: the owning module and both
  operands of `include_c "f.c" using "M.json"`), from which the
  frontend's own sidecar resolver finds the manifest and expected
  record. The independent image check uses that resolver on the
  locator, not a logical source identity. That the frozen literal
  persists this per-embedding locator, readable from an imported
  `.olean`, and that the resolver is a reusable public operation, are
  frontend dependencies (`lean-c-frontend` milestone 16, a
  `[from verified_extern]` request on #200). The AST proved is, after intake, the unit
  compiled; nothing is re-elaborated. The expected header record is the checked-in one that
  `include_c` compares with the record of its elaboration against the
  disk (`lean-c-frontend` milestone 16, *The expected record*). The
  frontend's documented lakefile pattern revalidates the lookups and
  bytes whenever a compiled literal is reused. It hashes
  host headers too, for example glibc's `<math.h>`, which `lean.h`
  includes in C when Clang's elementwise builtins are unavailable. On a
  host whose headers differ, rebuilding the module that uses `include_c`
  fails with an error naming the file. Hashing detects drift but does
  not supply the expected bytes, so from milestone 2, when fixtures
  freeze `lean.h`, the fixture builds take the pinned transitive header
  tree (`<math.h>` and what it reaches, from a pinned package fetched by
  hash) as the compiler's fixtures do, a prerequisite of milestone 2,
  with the fixture manifest selecting the frontend's pragma-free `math.h`
  overlay (kim-em/lean-c-frontend#200, which owns the profile; the same
  manifest as `lean-ffi-proofs`' fixtures), since disabling the builtins
  alone does not select it,
  and so is the built-in preprocessor accepting the toolchain's bundled
  Clang header root that `lean-ffi-proofs`' profile pins for
  `<stdatomic.h>` (kim-em/lean-c-frontend#213), or a compatible
  alternate profile. If that root also supplies `<stddef.h>`, the
  compiler's exception for the bundled `max_align_t` spelling (today's
  matches GCC's only) belongs with the written-alignment check, which
  runs on recorded source facts: it serves source parity and is not a
  gate of the initial AST-only `lvcc` exit, but after the repin that
  records those facts, when the frozen path runs the check
  (kim-em/lean-verified-c-compiler#293 section 5), a fixture using the
  bundled spelling needs the exception or a compatible header provider
  on the `lvcc` path too (kim-em/lean-ffi-proofs#9 says the same); the AST's effective layout
  still has to pass intake. The pinned profile includes
  `-DNDEBUG` at elaboration, since a flag given only when generating the
  object cannot change a frozen AST. For the same reason a unit whose
  entries use `LEAN_EXPORT` gets `-DLEAN_EXPORTING` in its pinned
  elaboration manifest, or marks the entries with an explicit
  `visibility("default")` attribute in source (milestone 6).
- **The manifest** per declaration: symbol, backend, ownership list, C
  prototype, unit constants, AST hashes, header records, the
  source-model settings the proof assumes (effective default visibility
  and the other options `lean-verified-c-compiler` milestone 14 makes
  inputs of `srcOf` and source startup), and the spec's name.
- **The supported configuration**, checked once per library as
  `asm_extern` checks it: the C backend of Lean, an x86-64 Linux target,
  no compiler-affecting environment variables, and C and link flags in an
  allowlist. `-DNDEBUG` is required for C externs.
- **Compilers.** The facet compiles only the frozen extern units, each
  with the compiler its level selects (*Compilers and guarantee levels*).
  Lean-generated callers are compiled by the toolchain's
  compiler, as in `asm_extern`'s supported configuration, under its
  `LEAN_CC` restrictions. Compiling Lean-generated C with `lean-cc` is
  `lean-verified-c-compiler`'s tracker target and bootstrap test, not a
  requirement here.
- **The `verified_extern.o` facet.** For each module with C entries, a
  reader executable imports the module and reads each unit's literal. At
  the `lvcc` level it calls `lean-cc`'s compile-a-frozen-AST API
  (`lean-verified-c-compiler` milestone 14), which returns the object,
  its unit record and the AST hash; the hash must match the manifest,
  and the facet also checks the returned unit record against the
  binding's proof (the effective source-model settings, such as default
  visibility, the frozen `systemFiles` set and the post-intake digest,
  as the image check does), so a wired native build refuses an object
  compiled from the right AST under the wrong settings. At
  the `clang` level it does not re-preprocess the original files, since
  clang's preprocessor need not give the same program (a raw clang
  invocation gives `__FILE__` a different string from the frontend's
  logical path, so `sizeof(__FILE__)` could differ from the value
  proved). It compiles the frontend's printing of the post-intake frozen
  AST through a checked AST-to-C operation that the CLI shares (it
  takes an AST, never source, and returns the printer's refusals as
  errors; a `[from verified_extern]` request on #200), after checking
  the `WellTyped` evidence, or checked elaboration provenance, that
  `lean-ffi-proofs`' `FrozenUnits` carries, and rechecking `WellTyped`
  on the post-intake AST it actually prints, as compiler #236's entry
  points do (the library printer does not type-check, and successful
  intake does not show the AST is valid C),
  with a facet
  fixture that exercises a refusal, at the pinned frontend, with the
  frontend's Clang printer profile selected explicitly in the checked
  AST-to-C operation (kim-em/lean-c-frontend#200, Testing 2, which owns
  the profile and its refusals, the elementwise-builtin refusal
  included) for both the initial build and the audit's recompilation,
  never generic emission, and with the pinned clang flags, so clang's
  input is a function of the proved AST; the
  printer's round trip (`lean-c-frontend`'s Testing 2 and 6, run with
  clang as well as GCC for this profile) is the evidence, and the
  printer joins the trusted base of the `clang` level. A unit that the
  Clang profile refuses is not compilable at this level.
  The clang facet records the AST hash, the frozen occurrence-keyed
  `systemFiles` set, the complete role-tagged occurrence list its intake
  used (compared with the proof-derived list), the post-intake digest, the effective source-model
  settings (derived or verified from the actual clang invocation, which
  is mandatory: copying them from the manifest would compare the proof
  with the expected settings twice), the frontend and clang versions and
  flags, and the object's digest, so the audit's input comparisons below
  apply at both levels; only the comparison with `lean-cc`'s returned
  unit record is `lvcc`'s. The audit also compares the recorded
  frontend, printer, clang version and flags with the approved profile
  before accepting an object, so a restored object built under an
  older pin is refused even when its record agrees with it. A restored
  object's record is not evidence that the object came from the proved
  AST, so the restore gate recompiles the printed post-intake AST at the
  pinned profile and compares the object's digest before Lake can load
  it; that clang's output at pinned flags is reproducible is part of
  trusting clang.
  The objects join the library's native facets. Lake's `nativeFacets`
  gives one file per registered facet, so milestone 1 allows one frozen
  C unit per module, and the facet's file is that unit's object. More
  units per module come later, with a packaging (for example a
  relocatable aggregate, as `asm_extern` uses) that keeps each unit's
  object and record identifiable for replay; the image check and replay
  driver must then reconcile the aggregate with its members. Nothing is cached across
  builds as evidence. A dependency cannot add a facet to its consumer, so
  the consumer's lakefile wires it in, as `asm_extern`'s does
  (`module_data` and an explicit `nativeFacets` override); the setup is
  documented. The setup also includes the frontend's lakefile pattern
  for every module that freezes a unit (`lean-c-frontend` milestone 16,
  *Rebuilds*), so that a restored module is revalidated against its
  header record. A test changes a header and checks that a cache hit is
  refused. The image check does not rely on that hook being wired in:
  for every frozen unit it revalidates the unit's header record itself
  against the pinned environment, as the frontend's revalidation does,
  and refuses a unit whose record no longer matches, so a consumer that
  omitted the hook gets a refusal, not a stale AST. The hook re-resolves
  the primary C file from its locator too (frontend milestone 16's
  public revalidation, a `[from verified_extern]` request), so a cache
  hit and a fresh elaboration agree after a source root is rebound. The image
  check also resolves the
  current checked-in manifest and compares it with the frozen record
  (a pinned macro changed without regenerating the record is manifest
  drift, which a fresh `include_c` rejects), resolves the primary C file
  again through the frontend's public revalidation, which owns the
  mapping and containment rules for both operands
  (kim-em/lean-c-frontend#200, *Rebuilds*), and checks its identity and
  bytes against the frozen primary-source record under that contract
  (a changed logical identity, changed bytes or a containment failure
  is drift; a checkout relocated with the same logical identity and
  bytes passes, as the frontend accepts it), and
  checks that
  the checked-in expected record exists and equals the one frozen in the
  module, since a reused module could otherwise pass after the expected
  record was deleted or replaced, which a fresh `include_c` would
  refuse. When the facet is missing, the facet itself never runs, so
  the diagnosis comes from an independent check, as `asm_extern`'s
  `facetcheck` does. It runs from this package on every executable the
  image check links, and names the missing setup. A library-only build
  can succeed with the facet missing, since Lake may stop at Lean
  artifacts or build a static archive without resolving symbols. The
  omission is then reported only at a later link that needs the extern,
  by the ordinary linker diagnostic for the missing symbol, as it is for
  a call within the same module.
- **Build levels**, as in asm_extern: *object-built* (`lake build`),
  *image-checked*, *replay-checked*. For a C unit at the `clang` level,
  image-checked means the link audit, the caller checks and the
  source-level certificate gates of *Compilers and guarantee levels*
  (`StartupOK`, `StartupEstablishes`, invariant preservation and source
  composition) only (*Merged image check and replay*), not that the
  bytes are proved.

## Compilers and guarantee levels (decision 6d)

The proof obligation is the same at both levels for a given guarantee
(sequential here; the concurrent head from milestone 7): `LeanCImplementsAll`
(the area-quantified `LeanCImplements`), a
statement about the frozen C unit in `lean-verified-c-compiler`'s C
semantics (`C.CImplements`). The level says how the object is built and
how far the guarantee reaches. Switching levels keeps a certificate
when both levels admit its unit; it does not make every clang binding
eligible for `lvcc`, whose additional checks can refuse a unit that
source intake accepts (`lean-ffi-proofs`).

- **`clang`** (the default). The facet compiles the frozen unit with the
  toolchain's clang at pinned flags (`-O2` and an allowlist). The
  flags must match the profile the proof used: a unit proved under the
  profile without strict aliasing gets `-fno-strict-aliasing`, a binding
  requirement the facet checks. Where the C semantics defines more than
  ISO C with no matching flag (it ignores `restrict`, whose promise
  clang exploits; `lean-verified-c-compiler` milestone 14 lists each
  such place), the attribute rejects units that use the construct.
  Undefined behaviour is not the only difference: such a consumer's compiler must also make the modelled implementation choices (`lean-verified-c-compiler`'s `docs/PROFILE.md`), for instance separate rounding of `a*b+c` where clang would contract it to an FMA (`-ffp-contract=off`), since a contracted result can take a branch whose safety the proof never established; the consumer pins a profile of flags matching every modelled choice, or rejects or discharges each difference explicitly. Calls are not the only difference either: clang folds or substitutes calls to library functions it knows (`strlen("abc")` to `3` at `-O2`), while the C model records an external call governed by its contract, so a trace proof could describe a call the delivered code never makes; the consumer disables builtin substitution for every contract-governed function (`-fno-builtin`, or `-fno-builtin-NAME` for each), or shows that each substitution preserves every guarantee it exports (the result, memory effects and safety, not only the trace). Nor does `-fno-builtin` stop clang from introducing calls of its own (`memset` for a large zero-initialised local aggregate whose address escapes, where the C model has stores, not an external call), so the consumer trusts the resolved helpers to perform exactly the stores the model has, whichever trace option it takes, and either excludes such compiler-introduced helper calls from the trace it exports or restricts the trace guarantees it exports. Here the consumer is this facet, and it pins
  such a profile, `-fno-builtin` for contract-governed functions included.
  It takes the first choice for compiler-introduced helper calls: they
  are excluded from the trace it exports, and trusting clang includes
  trusting that the libc the program runs with (on the ordinary
  shipping path the host's `libc.so.6`, an ABI-compatible copy, not
  the toolchain's) implements the helpers with exactly the stores the
  model has, a premise stated to users; milestone 4's allocation-complete trace claims are about
  the source proof's contract-governed calls, not the clang image's.
  That trust needs the generated helper references to reach those
  helpers, so the link audit checks that each compiler-introduced helper
  reference (`memset`, `memcpy`, `memmove`) resolves to the C library,
  not to another definition in the link. At run time a
  dynamic executable can still load another provider (eager binding
  changes when resolution happens, not which provider wins), so that
  the audited resolution holds when the program runs is a premise
  stated to users, for the compiler-introduced helpers and equally for
  every ordinary external function and data reference the relink audit
  checks (each must resolve at run time to the audited provider or to
  one meeting the same contract), for ordinary shipped executables as well as in a
  loader scope outside Lake (an `RTLD_GLOBAL` plugin, an embedding
  executable); the helpers are excluded from the exported trace on the
  strength of that premise. The guarantee: *the C is proved to compute the Lean definition*; that the
  object computes what the C does is trusted (clang, at those flags, on a
  program the proof shows free of undefined behaviour; the C semantics
  agreeing with clang's x86-64 target in sizes, alignment and
  implementation-defined behaviour; clang reading the same program the
  frontend elaborated). `LeanCImplementsAll` is invariant-relative, so
  at this level too the audit requires source-level evidence that the
  invariant is real, composed over the `clang` partition (in a mixed
  image the `lvcc` partition is composed separately for `toImage`, and
  the cross-partition reference check stays image-wide):
  `StartupEstablishes` for the image's clang C units (the
  units' startup establishes `Inv`) and every admitted entry's
  preservation of the one common `Inv`, with the same escaped-storage
  condition as the `clang` audit (no escape, or preservation across
  every environment transition, `callIn` and callback operations
  included), replayed with the proofs; a
  theorem with `Inv := fun _ => False` binds nothing. `StartupEstablishes`
  alone can be vacuous (an undefined static initialiser sends source
  startup straight to `wrong`, with no waiting state), so the clang
  audit also requires the source-level `StartupOK` for the image's C
  units, a C-level statement that needs no `lvcc` image theorem.
  `StartupOK` alone checks initialisers for a supplied memory, so the
  audit also requires the source link's well-formedness (`L.WF`) and a
  valid source startup (an initial memory of the linked units, as the
  compiler's `openInit` takes), with the `StartupOK` proof ranging over
  every source start the guarantee allows (every placement of the
  linked units' statics, not one witness); that the live clang image starts in a
  corresponding state is part of trusting clang and the loader. At
  this level no image area is constructed: `LeanCImplementsAll` holds
  for every admissible area, and that the loaded image's footprint is
  admissible is a stated premise, part of trusting clang and the
  loader. The audit also requires the source-level composition evidence
  `lean-ffi-proofs` specifies for the binder: the proofs lifted to the
  linked units and transported to one common environment, with escaped
  invariant storage ruled out or every environment transition between
  entries proved to preserve `Inv` (the standalone environment steps,
  and the memory operations each `callIn` and admitted callback entry
  carries, which can write escaped storage before the entry proof
  applies, as compiler milestone 14's invariant-relative `toImage`
  requires; the `lvcc` gate checks the same), since startup and preservation by admitted
  entries alone do not give `Inv` at every call once the environment
  can write storage whose address escaped. These are C-level
  statements and need no `toImage`. It needs `C.CImplements`,
  `CallInTotal` and `c_exec` from `lean-verified-c-compiler` milestone
  14's first exit, in its invariant-relative form, and the source
  `C.StartupOK` statement, which `VerifiedCCSpec` already has (its
  proof for the image's units is the binder's input), not `toImage`,
  the image check, PIE/PIC or the image-level startup obligations of
  milestone 8. Milestone 1 uses the first exit's fixed source
  configuration (default visibility, no attribute overrides) and
  refuses others until compiler milestone 14's link interop makes the
  configuration an input of the source model.
- **`lvcc`**. The facet compiles the frozen AST with `lean-cc`, and the
  image check carries the proof to the linked bytes through
  `CImplements.toImage` (*The trust story*). It needs everything that
  milestone 8 lists.

The selector:
- a package option (in the lakefile, read by the facet) sets the default;
- `@[verified_extern (compiler := lvcc) spec]` overrides it for one
  declaration (`clang` likewise);
- the manifest records each symbol's level, `#extern_info` prints it,
  and the reader can require a minimum level for a target (for example
  `lvcc` for every symbol a release executable links);
- one image can mix levels. Both compilers follow the x86-64 SysV calling
  convention, so the objects link together. The image check applies the
  `lvcc` checks to the `lvcc` units and the link audit to all of them.
  The facet compiles whole frozen units, so the level is per frozen
  unit: declarations bound to one unit that select different levels are
  rejected, and a certificate whose `FrozenUnits` includes a unit
  built at the other level is rejected, at either level (`link` adds
  units but cannot remove one, and each level's audit composes only
  its own partition), unless a checked bridge exists.

## Merged image check and replay

- **`lake run verified_extern_imagecheck <target>`** performs the link
  itself, as Lake would, with `lld` and the toolchain's sysroot, in the
  checked link profile of `lean-verified-c-compiler` milestone 14 for
  images with `lvcc` units. Milestone 1 ships before that profile, so
  for clang-only images the driver uses its own relink profile with the
  same two rules below (eager binding, certified sections retained),
  which the milestone 1 test checks. That
  profile adds `-Wl,-z,now`, because `lean-cc`'s PIE check refuses lazy
  binding, and disables section garbage collection, because the theorem
  places every compiled section, so that no certified entry is
  discarded. Lake's link appends the toolchain's `--gc-sections`, and the
  last of the two flags wins, so the driver removes the enabling flag or
  puts `--no-gc-sections` last, as milestone 14's profile requires. A
  test checks that an unreferenced certified section survives the
  milestone 1 relink. These
  flags belong to this driver's own link profile, not to the consumer's
  `moreLinkArgs`, which `asm_extern`'s configuration check requires to
  be empty. It then checks:
  - the link inputs: this driver owns the audit. It admits Lean's caller
    objects, C objects only through their verified unit records,
    `asm_extern.o`, and an allowlist of the pinned toolchain's own
    inputs: startup objects, the Lean runtime and the system libraries,
    as `asm_extern` allows them. Allowlisted inputs are still audited:
    none may define or reference a verified symbol. It then runs the backends' checks (`asm_extern`'s own
    link-input audit would refuse `verified_extern.o`, so it is not used
    for mixed images);
  - the binding of inputs to proofs: the actual linker inputs,
    selected archive members included, are reconciled with the facet's
    inventory. For each C unit the driver recomputes the digest of the
    AST it replays and compares it with the AST the binding's proof
    names, even when object and record agree with each other. Intake
    also takes the frozen `systemFiles` set, which changes what is
    pruned without changing the AST, and `LinkedFrom` names the
    post-intake unit, so the driver compares the `systemFiles` set (in
    the frontend's occurrence-keyed form, with the inclusion index, the
    same form in intake, unit records and proof replay, since a
    path-only set loses which inclusion of a twice-included header was
    a system one) and
    the post-intake digest with the proof's unit identity too, and the
    complete role-tagged occurrence list likewise (a user inclusion
    that leaves no AST node is not in the system subset, and intake
    rejects a header with both roles from it while the compiler's
    per-definition origins are unavailable; once they are, it prunes
    only definitions whose origins are all system occurrences, and the
    audit follows the producer's intake). At the `lvcc` level the
    driver passes the proof's ordered inputs (the post-intake programs
    and semantic settings, not build-specific tags) to the standalone
    checker, which forms the tagged list from the records, validates the
    tags against placement and compares the rest canonically
    (kim-em/lean-verified-c-compiler#293's proof identity, section 6), so
    a certificate is reused in another package namespace without a new
    proof;
    the digest is only a lookup key, and an object and record agreeing
    with each other do not establish that equality. That checker accepts
    different frozen inputs that give the same post-intake unit, so the
    binder itself checks that each record's pre-intake AST and intake
    inputs are its own frozen artifact's, where it relies on them. The
    reader extracts the source-model settings from the bound theorem
    (`LeanCImplements`' configuration argument) and the driver compares
    them with the manifest and with the effective ones in the unit
    record, since two compilations of one AST can differ in symbol
    reachability;
  - for C units at the `lvcc` level: `lean-cc`'s standalone image check
    against their unit records;
  - for C units at the `clang` level: the object's digest is the one the
    facet recorded for that AST hash and header record, and it defines no
    global symbol other than its verified ones (*Every entry into the C
    units is admitted*); since a selected object (a locally reused one,
    an archive member) need not have passed the facet's restore gate,
    the audit itself recompiles the printed post-intake AST at the
    pinned profile for every selected clang object and compares digests,
    so agreement with the record alone is not accepted; and, since a
    byte-identical object can still be bound to an uncovered provider,
    the audit reads the actual relink's resolution of each of the
    object's ordinary external function and data references and checks
    that it resolves to a provider under the contract the proof assumed
    (the composition condition of kim-em/lean-ffi-proofs#9), not only
    in the composed source units;
  - for assembly routines: `asm_extern`'s routine checks;
  - for both: each caller object is a deterministic recompilation of its
    module's C file, and every reference to a verified symbol comes from
    a checked caller; and, for an ordinary Lean caller admitted to a
    safety-only entry, the caller-safety evidence of
    kim-em/lean-ffi-proofs#9 names the exact caller object the link
    selects (its digest, and the Lean declaration and module revision it
    was emitted from), so a stale C file and its matching object cannot
    pass with evidence about a different caller, and covers the
    downstream uses of the weakened result as kim-em/lean-ffi-proofs#9's
    rule (which owns it) requires, transitively through every Lean
    caller the result escapes to, or the binding is refused; the same
    object-and-revision check applies to every downstream caller object
    the evidence relies on, up to the point where the original result
    contract is re-established, not only to the direct caller.

  It writes the checked image and `image.json`, which records the image's
  digest and the inventory of certificates and module artifacts the check
  used. Ship that copy.
- **`lake run verified_extern_replay --image <target>`** re-runs Lean's
  kernel on each certificate's closure, including the `VerifiedCCSpec`
  and `lean-ffi-proofs` definitions it mentions, and on the clang
  audit's source-gate proofs (`StartupOK`, `L.WF`, the valid source
  startup and the composition proofs), on the `lvcc` image's invariant
  discharge (the evidence its image check used that every environment
  transition preserves `Inv`, or that no invariant storage escapes,
  as compiler #236's invariant-relative `toImage` requires), on the `lvcc` image's layout
  proofs (`AreaAdmissible` and footprint coverage for every allowed
  loader placement, which the per-entry certificates do not depend on),
  on the adaptation proofs of every binding with a custom spec or
  representation (that its spec implies `LeanFnSpec.of`, and that its
  representation agrees with the canonical `LeanRepr`), which tie the C
  theorem to the bound Lean function without being its dependencies,
  on the caller-safety evidence used for each selected caller of a
  safety-only entry (at both levels; it need not be a dependency of the
  entry's own proofs), on the separate evidence behind any reported
  no-allocation claim of an ordinary binding (that every reachable
  foreign contract rules out otherwise unobserved allocations, and the
  proof for any allocator defined in a verified unit, whose calls are
  not trace events) when it is supplied at the image gate rather than in
  the entry certificate,
  and on the coverage proof the
  reader uses to show that live Lean calls meet the bound theorem's
  entry conditions (its scalar placement condition included), all
  recorded in `image.json` as replay roots directly or through a merged
  certificate, since a per-entry certificate does not depend on them, in a fresh process per
  module, and checks the axioms again. It first verifies the image digest
  and the inventory in `image.json`, and replays exactly those artifacts,
  as `asm_extern`'s image replay does. A rebuild cannot then mark an old
  image replay-checked.

## Difftest

`asm_extern`'s generator calls a symbol against its compiled prototype
on generated inputs. Extended here:
- object arguments of every supported type, built by Lean code, the
  runtime and compaction;
- results compared with the bound spec's comparator. That is `==` by
  default. Floats are compared by bits, except NaN results: a C
  binding's spec permits the NaN payloads `lean-hardware-float`'s C view
  allows, so any permitted NaN is accepted. The canonical expected NaN
  applies only to assembly externs, whose `asm_extern` contract requires
  it. A type whose `BEq` does not capture the contract names its
  comparator;
- after each call, an RC check in a counting build of the runtime. On
  a quiescent run, with no other thread active, it checks
  `lean-ffi-proofs`' `RCBalanced` relation on the counts before and
  after, with that relation's cases: for surviving counted objects,
  each count changes by the change in in-heap references, minus
  consumed, plus produced, for the spec's ownership; persistent objects
  and the two sticky thresholds follow the model's exceptions. Fixtures
  cover an owned result that returns a persistent child and a sticky
  count. Counts alone do not check lifetimes: a call can leave every
  pre-existing count right while leaking a fresh temporary, and a freed
  object has no count after the call. So the counting runtime also
  tracks allocations and frees, and the check computes reachability
  from the surviving roots: every block allocated during the call
  (raw `mi_malloc` blocks included, not only Lean objects) is freed or
  is an object reachable from the result or a surviving root, or is
  backing storage owned by such an object (a separately allocated
  backing buffer), the same
  rule as `lean-ffi-proofs`' `AllocView` postcondition, which every
  lifetime-certified binding meets with that postcondition's rule on
  retained private blocks (kim-em/lean-ffi-proofs#9, which owns it),
  whether or not it claims `reuses` (a sticky count
  explains why the runtime does not free an object, but does not
  exempt it from that rule), and every
  object freed was unreachable and at its logical final drop, as
  `RCBalanced` requires. Each free records the count path that led to it,
  including Lean's path that frees from a single-threaded count of one
  without writing zero. These checks see count transitions and
  reachability; they do not track every alias, so a premature free
  whose remaining alias is dropped before return is not claimed to be
  caught (*Open for the implementing PRs*). So an owned
  argument may be released or transferred to the result, a child freed
  with its parent may lose a count, and a borrowed object's child may
  gain one for an owned result. Nothing leaks. Threaded difftests
  (milestone 7) cannot use before-and-after counts, since other threads
  change them legitimately, and `lean-ffi-proofs`' per-call ownership
  relation is a proof-level object, not a runtime observation. So the
  threaded ownership check needs a harness that attributes each
  reference-count transfer to its invocation, a dependency of milestone
  7: an instrumented runtime build together with an instrumented build
  of the frozen units, since most RC operations are inlined from
  `lean.h` into them (built here, or a `[from verified_extern]` request
  if a producer must supply part of it). Milestone 7 is not complete
  without it.

The same harness runs for both backends.

## Relationship with asm_extern (decision Q-C)

`asm_extern` already has an attribute, a reader, facets, an image check,
replay and a difftest.

**Decided: the attribute and its backend registry live here.**
`asm_extern` requires `verified_extern/core` and registers `Implements`
as one backend, next to the C backend, whose registered heads are
`LeanCImplementsAll` and, from milestone 7, the concurrent head that
`lean-ffi-proofs` publishes; the registration is this package's;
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

The informal guarantee, at the `clang` level: *this extern's C
implementation is proved, in `lean-verified-c-compiler`'s C semantics, to
compute its Lean definition under Lean's calling convention and its
reference-counting discipline*, modulo the components above,
`lean-ffi-proofs`' trusted definitions, the C semantics and the frontend's
elaboration, and clang as *Compilers and guarantee levels* lists.

At the `lvcc` level, for an image-checked build, it adds: *and `lean-cc`'s
correctness theorem carries that proof to the bytes linked into the
executable*, so the C semantics, the compiler and the frontend's
elaboration for the theorem about the frozen AST leave the trusted base
(the theorem about the linked bytes needs neither; a claim about the
handwritten source still trusts, at both levels, the elaboration and
the C semantics' adequacy, since no level proves that the C elaborates
to the intended AST or that the semantics gives that AST its intended C
meaning), which then holds the components above,
`lean-ffi-proofs`' trusted definitions and
`lean-verified-c-compiler`'s trusted base. The *Assumptions* below that
concern Lean's runtime, the host and concurrency (callers' validity,
`LEAN_ABORT_ON_NONLINEAR`, the environment's progress and contracts, the
floating-point environment, no interference during a sequential call,
quiescence and safe publication, and the closure premises) apply at
both levels; the rest of this section, the premises of `toImage` and what
the image check establishes, is about the `lvcc` level. `README.md`'s
guarantee points to that split.

`CImplements.toImage` has premises, and `docs/TRUST.md` says which of
them this repository establishes and which remain assumptions.
- **Established:**
  - the linked image is the one the theorem talks about (the image
    check);
  - every reference to a verified symbol comes from a checked caller
    (the reader and the audit);
  - each call's ownership and C prototype match the proof;
  - `AreaAdmissible` for the linked units and the area the binder
    constructs: the image check discharges it before instantiating each
    `LeanCImplementsAll`, so a theorem that passed attribute checking
    is usable for this relink or the check fails;
  - source safety from a matching start: Lean calls in only to admitted
    symbols, each with a proof. `lean-ffi-proofs` lifts every proof to
    the image's complete C unit list (`LeanCImplements.link`) and
    transports it to one common admitted environment
    (`LeanCImplements.transport`), so `toImage` applies to the linked
    program, not just to each unit alone. `link` has side conditions:
    at first, the unit lists may neither call nor otherwise reach each
    other's symbols, and every external reference must resolve as it
    did in its proof. The image check checks them, and rejects other
    compositions until the producer supplies their contract-discharge
    and termination results;
  - one common invariant: `transport` needs every admitted entry of the
    image's unit list to be proved over the same private-state
    invariant `Inv`, preserving it, and `Inv` to be established by
    startup (`lean-ffi-proofs`' `StartupEstablishes`). Without that, two
    entries sharing a `static` object need not compose. The merged
    certificate names `Inv`, the image check requires each bound
    theorem to use it, and the replay inventory includes the
    preservation and startup proofs; and, as at the `clang` level,
    escaped invariant storage is ruled out or the intervening
    environment steps between calls are proved to preserve `Inv`
    (`lean-ffi-proofs`' transport contract), since startup and
    preservation by admitted entries alone do not give the next call's
    precondition;
  - in a mixed image, the theorem's unit list is the `lvcc` units only.
    The mixed-image exit is limited to units called independently: a
    direct call between a clang unit and an `lvcc` unit is rejected until
    a checked contract and termination bridge for it exists, since
    `LeanCImplements.link` excludes independently proved units that
    reach each other's symbols:
    `LinkedFrom` cannot be established for a clang object from its
    digest, so the clang units are foreign code to that theorem, with
    the checked boundary conditions of any foreign component (placed in
    foreign sections, reached only through declared external symbols,
    their calls into the `lvcc` units admitted by the top-level
    contract only as the image's own top-level entries, never from a
    clang unit by name or by address, until the bridge above exists).
    Since the audit sees linker references, not addresses passed at run
    time, a mixed image is refused if a function address of either
    partition can reach the other without a linker reference (an
    `lvcc` entry's address passed to a clang unit, or a clang function's
    address passed through the environment to an `lvcc` unit, as an
    argument, a stored function pointer or a registered callback)
    unless the gate establishes that every indirect target stays in its
    own partition or a checked bridge covers it. The same refusal applies
    across the C–assembly boundary in every image that mixes C and
    `asm_extern` routines, whatever C levels it has: a runtime-supplied address
    from C to an assembly extern, or back, is refused unless the gate
    establishes it stays in its own backend, since kim-em/lean-ffi-proofs#9
    excludes the ABI-and-memory bridge from these milestones. The same partition is used for `AreaAdmissible`, for
    startup and for `link` and `transport`;
  - `StartupOK` for the exact linked C unit list's static initialisers.
    The image check requires this proof for the unit list it links, and
    the replay inventory includes it. It proves the initialisers safe,
    not that the actual startup matches;
  - footprint coverage: the binder constructs `E.imageArea` from the
    compiler's full footprint predicate (`Open.footprint`), not just the
    C units' segments: the text hull containing foreign callees, the
    foreign object ranges, the runtime stack and the boundary space
    below it, all at their relocated addresses. It proves coverage for
    every loader placement the guarantee allows, as
    `lean-verified-c-compiler` milestone 14 requires separately from
    `LinkedFrom`.
- **Assumptions:**
  - `Open.LinkLoaded`: the loader maps and relocates the image as the
    linked file describes;
  - the boundary relation (AbiMatch) for live calls: `ImageGuarantee`
    covers calls whose machine entry state AbiMatch relates to the
    source entry state. The callers are Lean's emitted C compiled by the
    toolchain's own C compiler, not `lean-cc`, so nothing here proves
    that relation; it rests on that compiler following the SysV ABI for
    the checked prototype, a trusted premise that `docs/TRUST.md`
    states. For a narrow result (any final EmitC result type narrower
    than 32 bits: `UInt8`, `UInt16`, `Int8`, `Int16`, `Bool`, and enums
    lowered to 8 or 16 bits) the caller
    compiled by clang can rely on its extension to 32 bits, which the
    compiler's theorem does not observe (it sees the result-width bits,
    `docs/PROFILE.md` there), so at the `lvcc` level such signatures are
    refused until the compiler's theorem or the image check covers the
    extension (a `[from verified_extern]` request). That covers registers and addresses, not the shared memory
    behind them. The match between the modelled target's shared bytes
    after the entry's operations and the source entry state is part of
    the theorem: kim-em/lean-verified-c-compiler#293 (section 4) puts it
    in the continuation invariant established from matching startup.
    What stays a trusted premise is that Lean's runtime supplies live
    objects of the stated extent and provenance (each object a live
    block of its extent, heap-backed objects with the allocator
    provenance `lean-ffi-proofs` assumes), part of Lean's runtime
    premise (`LeanEnv.topLevel`); representing such blocks in the
    compiler model does not establish that live callers meet it.
    Entry coverage, which is proved, must also give provenance to child
    pointers. Existing rules give it where the pointee is already
    announced and exposed, and tagged immediates (an `Array UInt8`'s
    elements) need none; compiler #24 (pointer-containing foreign
    storage) blocks only signatures with valid inputs that those rules
    cannot cover, at entry or in a reachable runtime response (a
    `lean_copy_expand_array_nonlinear` result whose children's pointees
    were never exposed);
  - private state at a live call boundary is not trusted: the
    compiler's call-local theorem relates it through its continuation
    invariant, established at every covered entry from the matching
    startup and the preceding execution;
  - the actual startup matches the source startup that `StartupOK` is
    about;
  - Lean's callers satisfy the top-level contract: valid objects and
    sound counts;
  - `LEAN_ABORT_ON_NONLINEAR` is unset in the running process's
    environment: the runtime reads it with `getenv`, and with it set
    `lean_copy_sarray_nonlinear` panics on a linear-marked array, which
    is not a permitted end (from milestone 4, for `xorInto`'s copy
    path). This is a condition stated to users of a shipped image, not
    a build-time check;
  - the environment (Lean's runtime and the host) makes progress on its
    own work and keeps its contracts;
  - for bindings that use floating point, the compiler's
    floating-point environment premise: the default MXCSR control bits
    (rounding, flush-to-zero, denormals-are-zero, exception masks) and
    the default x87 control word at every transfer into compiled code,
    the entry and every return from a foreign call, which Kraken does
    not model, so neither AbiMatch nor the environment contracts catch it;
    and that no foreign component's observable behaviour depends on the
    floating-point status flags compiled code leaves behind (a callee
    branching on `fetestexcept`), the floats design's second premise
    (`lean-ffi-proofs` lists the same premises);
  - native stack headroom, at both levels, as `lean-ffi-proofs`' trust
    story states it (kim-em/lean-ffi-proofs#9, which owns the premise):
    at `clang`, enough native stack at each call; at `lvcc`, the
    witnessed stack fault `toImage` allows unless a stack-bound
    certificate and the entry headroom premise rule it out; stated to
    users;
  - at entry, at both levels and for sequential certificates too, the
    MT count premise of `lean-ffi-proofs`' trust table
    (kim-em/lean-ffi-proofs#9, which owns its statement: the drop-only
    band, frozen counts, the entry ledger and skipped updates);
  - no other thread acts during a call. The proofs are sequential. An
    argument tagged multi-threaded is covered, but concurrent
    interference during the call is not. This stays the premise of every
    binding without a concurrent certificate, after milestone 7 too: an
    entry that mutates private `static` state, proved with a sequential
    `Inv`, can race with itself even with no Lean object argument, and
    the compiler's data-race-free theorem does not apply. Only a binding
    whose concurrent certificate covers its private state as well as
    the Lean heap (a concurrent theorem form from `lean-ffi-proofs`
    milestone 5, registered as its own head next to
    `LeanCImplementsAll`, which wraps the sequential theorem; the reader
    and image check tie it to the same binding, the same `FrozenUnits`,
    symbol and spec, before granting the concurrent guarantee) gets, from
    milestone 7, the narrower interference and safe-publication premises
    of `lean-ffi-proofs` milestone 5 instead (kim-em/lean-ffi-proofs#9,
    trust table and milestone 5, which own them). The concurrent compiler corollary
    does not extend the guarantee to arbitrary concurrent heap changes.
    A certificate for one entry does not give the compiler's
    data-race-free premise for the whole linked program either: two
    calls of another, sequential-only extern can race on its own
    `static`. So the concurrent guarantee holds for an image only if
    every C binding that can run concurrently has a concurrent
    certificate covering its state. A sequential-only binding keeps the
    full premise above for each invocation, Lean threads included, not
    only a ban on overlapping calls into the C units: a Lean worker can
    change the count of an object the extern reads without entering any
    C unit, and the sequential proof cannot then establish the prefix
    that a later concurrent-certified call relies on. Every conflict
    involving a sequential-only entry, with another sequential-only
    entry or with a concurrent-certified one, is also ordered by a
    happens-before edge (or both run on one thread), unless the entries
    are proved not to share conflicting state: two such calls writing a private `static`
    one after the other through a relaxed handoff still race, so
    non-overlap alone does not give the data-race-free premise. Ordering
    does not make a sequential certificate a statement about the
    concurrent C semantics either (mixed-width atomic access can go
    `wrong` even on one thread), so a concurrent image with a
    sequential-only entry is covered only through a checked lift of that
    entry's sequential proof to the concurrent semantics, which keeps
    its functional guarantee, or through concurrent safety evidence for
    it meeting `lean-ffi-proofs` milestone 5's full safety-only rule
    (kim-em/lean-ffi-proofs#9, which owns it: preservation, the caller
    frame, valid results and only traced out-of-memory ends), as the
    acceptance and replay requirement at both levels; safety evidence
    does not transfer the postcondition, so such an entry is marked
    safety-only in the image inventory and the binding's documentation,
    with no functional guarantee in that image, and milestone 8's image
    check rejects a mixed-certificate image with neither; the image
    inventory names that exact lift, or the safety evidence together
    with every preservation proof it is admitted with, and the separate
    evidence for any totality or `reuses` claim the image reports for a
    safety-only entry (kim-em/lean-ffi-proofs#9), as replay roots
    (directly or through the merged certificate), so such an image is
    replay-checked only with all of them independently checked. The
    safe-publication premise above applies whenever an entry reads
    state handed off from another thread, in an image with only
    sequential certificates as well as in a concurrent one (a `ByteArray` handed over through a relaxed
    store before a sequential-only call, with no overlap, is still a
    race without the happens-before edge). That is a premise stated to
    users. A process end initiated by another
    thread (its allocation failing) is an environment outcome, not one
    of the bound call's `ends`, and the concurrent image theorem must
    distinguish the two (`lean-ffi-proofs` milestone 5's request);
  - for closure-argument bindings, the closure premises and the
    `lean_apply_*` coverage rule of `lean-ffi-proofs`' trust table
    (kim-em/lean-ffi-proofs#9, which owns them): `lean-ffi-proofs`'
    conditional closure binding (milestone 7), with coverage relative to
    those premises, which `docs/TRUST.md` states to users;
  - no callback from inline assembly: a pending inline-assembly block
    that may touch memory (the compiler's `asmMemory` predicate: a
    `memory` clobber, or nonempty basic `asm`) admits callbacks through its `AsmContract`
    (compiler milestone 14), which neither the caller audit nor the
    foreign-call contracts cover, so the image check rejects such a
    block in a bound unit unless its contract admits no callback into
    the units, at both levels (at `clang` too, since conformance to a
    contract that permits a callback does not establish the callback's
    entry preconditions); at `lvcc` the producer's stricter rule
    applies: `toImage` requires memory-touching blocks to be absent
    (kim-em/lean-verified-c-compiler#293, section 4) until both the
    compiler's inline-assembly lowering and AbiMatch cases and #237's
    shared-state extension of `AsmContract.allowed` land, so the `lvcc`
    level refuses any bound unit with such a block until then, even one
    whose contract admits no callback, and a source-admitted binding is
    not promised an image guarantee before then;
  - inline assembly conforms to its declared `AsmContract`: forbidding
    callbacks does not show that the instructions keep the contract's
    memory and control-flow effects, which the compiler treats as
    trusted, so a bound unit with inline assembly carries this as an
    explicit premise of its guarantee, reported by the binding, at both
    levels;
  - for threaded bindings, totality only under fair scheduling of the
    invocation's thread together with the runtime's progress; without
    it the shipped guarantee is safety and correctness on return, as
    `lean-ffi-proofs` milestone 5 states.

**Open for the implementing PRs** (implementation decisions, not
design):
- the milestone 1 PR (rounds 19 and 20): how the clang facet derives
  or verifies the effective settings from the actual invocation (that it
  does is required above);
- the milestone 1 PR (round 22): the facet's refusal fixture injects the
  error at the printer boundary, since the frontend's real refusals need
  constructs the first-exit slice does not admit; an end-to-end refusal
  fixture waits until intake admits one;
- the milestone 1 PR (round 19): the independent image check passes
  Lake's module-to-source mapping to the frontend's sidecar resolver,
  and refuses when it is unavailable;
- the milestone 2 PR (round 19): `STATUS.md` rows for the two
  borrowed-object compiler blockers (read-only foreign storage,
  image-resident objects), apart from the proofs;
- the milestone 7 PR (round 19): *Compilers and guarantee levels* says
  that changing compilers keeps the certificate, while a concurrent
  guarantee needs the concurrent head;
- the milestone 1 PR: compiler issue #239 (milestone 14's first exit)
  still describes the plain `CImplements` interface; it is brought up
  to the invariant-aware and trace-aware forms milestone 1 needs, and
  `STATUS.md`'s waiting list is split by exit;
- the milestone 8 PR: compiler issue #240 (`toImage`) still describes a
  lift with no statement change beyond AbiMatch; it is brought up to the
  invariant-aware `toImage` and the image-side trace outcome;
- the milestone 7 PR: evidence for per-call ownership transfers that
  write no count (edges, held references and transfers in flight, as
  `lean-ffi-proofs` accounts for them), beyond attributed RC effects;
- the milestone 7 PR: `lean_apply_*` can run a closure compiled from
  Lean-generated C, whose inline RC operations (a `lean_dec_ref_known`
  on its count-one path) the harness does not instrument; either the
  RC difftest instruments the callbacks it exercises or its check is
  limited to fixtures whose callbacks have no unobserved RC effects;
- the difftest milestone 3 PR: whether the counting runtime tracks live
  ownership at each free, so that a premature free of an aliased fresh
  object is caught, or the difftest keeps its narrower claim.

## Coordination

- **Producers:** `lean-ffi-proofs` (`core`, `c`),
  `lean-verified-c-compiler` (milestone 14's first exit: `C.CImplements`,
  `CallInTotal` and `c_exec` for the `clang` level, and for the `lvcc` level the compile-AST API, the
  standalone image check, `toImage`, `lean-cc` as Lake's compiler;
  milestone 6),
  `lean-c-frontend` (milestone 16), and `asm_extern` (its backend, per
  Q-C).
- Requests follow the companion plans' *Coordination* rules, titled
  `[from verified_extern] ...`. One such request asks
  `lean-verified-c-compiler` to publish milestone 14's C-level part
  (`C.CImplements`, `CallInTotal`, `c_exec`) before `toImage` and the
  image check, since the `clang` level and `lean-ffi-proofs` milestone 1
  need only that part (kim-em/lean-verified-c-compiler#261; #236 makes
  it milestone 14's first exit).
- **Expected dependencies.** The companion plans' dependency table has
  this row for the work this repository consumes:

  | Consumer milestone | Needs |
  |---|---|
  | `lean-verified-c-compiler` 14, first exit (the C-level part) | nothing from another repository (it tests the mixed-role rejection with supplied occurrence lists); obtaining occurrence roles from real preprocessing, and origin-aware pruning, wait on `lean-c-frontend` 16 (kim-em/lean-verified-c-compiler#236 owns this row) |
  | `lean-verified-c-compiler` 14, C-level slices that do not consume the frozen-AST API (memory-aware contracts, contract libraries, foreign storage announcements, the source FOLLOWUP-7 step) | nothing from another repository |
  | `lean-verified-c-compiler` 14's image-check part (`toImage`, the frozen-AST compile API, the AST-only image check, the loaded-call fixture; kim-em/lean-verified-c-compiler#293, which owns this row, its section 8) | the published frontend freeze through the first CFrontend repin, not `lean-c-frontend` 16's outstanding deliverables nor the parity exit; a milestone 8 blocker |
  | `lean-verified-c-compiler` 14, the exits that consume the frozen-AST or pinned-elaboration API (as kim-em/lean-verified-c-compiler#236's Coordination row, which owns it, scopes them; not the inih or ordinary Lake PIE exits) | `lean-c-frontend` 16; and, for the parity exit, the compiler driver's pinned-environment mode (kim-em/lean-verified-c-compiler#236's deliverable, built on #215's built-in preprocessing path; #236 owns both), not a milestone 8 blocker (#293 does not need it) nor a dependency of the `clang` exit; #215 also gates #236's ordinary Lake PIE exit, which milestone 8's Lake-linked images need |

## Milestones

Milestones 1–7 are at the `clang` level, where *image-checked* for a C
unit means the link audit, the caller checks and the source-level
certificate gates (*Build levels*); milestone 8 adds the `lvcc`
level for all of them.

0. **Phase 0: lean-cc into asm_extern.** One scalar C function compiled
   by `lean-cc -S` at a pinned compiler commit, read by `include_asm`, and
   proved with `asm_exec`, as asm_extern's SipHash example does with
   clang's output. `lean-cc -S` appends a `.note.vcc.unit` section with
   checkout-specific paths, which `include_asm` refuses. So the fixture
   is the assembly with that note removed by a documented, deterministic
   export step. Removing the note is not enough: `lean-cc`'s output also
   has `.section .text` and section-anchor metadata that `include_asm`
   refuses, and its labels carry a unit tag hashed from the canonical
   source path, so a fresh checkout changes the bytes. The export also
   rewrites those directives and fixes the tag, or else a
   `[from verified_extern]` request asks `lean-cc` for an
   `include_asm`-compatible mode with a path-independent tag. It tests
   whether `lean-cc`'s output passes `include_asm`'s filter and profile.
   The directives and the tag may not be all: the first experiment
   (verified_extern#2) found that `lean-cc`'s output also has indirect
   local jumps and register-addressed spill stores, which the profile
   refuses. So the export also rewrites those, or the fixture is a
   function that avoids them. The proof and the image check cover the
   normalized assembly, not the unedited `lean-cc -S` output. CI starts
   here. `asm_extern`'s image check needs GNU `as` and `ld` and LLVM
   15's `llvm-objdump` and `llvm-readobj`, so CI installs them. Exit: it
   builds, is bound, passes `asm_extern`'s image check, which CI runs on
   the checked link, not just the Lean proof, and CI regenerates the
   assembly byte-identically. Its proof breaks when
   `lean-cc`'s code generation changes, which is expected.
1. **The attribute and the C backend, scalars** (phase 1).
   - `core`: the attribute, registry, checks, manifest, command form,
     `#extern_info`, classification for scalar signatures, the reader.
   - `c`: the freeze check, the facet at the `clang` level, the
     compiler selector (recorded in the manifest), the merged link audit
     (C units only), replay.
   - Difftest for scalar signatures.
   - Needs: `lean-ffi-proofs` milestone 1's published scalar
     `LeanCImplementsAll` proofs, with `LeanFnSpec.of` and its coverage
     proofs (binding them is this milestone's integration exit,
     downstream of that one); `lean-verified-c-compiler` milestone 14's
     first exit, its C-level part (`C.CImplements`, `CallInTotal`,
     `c_exec`), published before `toImage` and the image check, in the
     form `lean-ffi-proofs` needs: the trace-aware source interface
     (`ends` as a predicate on the invocation's trace, and a
     `CallInTotal` that carries it; a hard dependency, with no
     fallback) and the invariant-aware `C.CImplementsFrom` and
     `StartupEstablishes`, and occurrence-aware slice intake (the
     occurrence-keyed `systemFiles` that `FrozenUnits` needs; the
     current slice classifies by file path), which the first exit must
     include rather than the later compile-AST work (a `[from
     verified_extern]` request on #236); a source-level `StartupOK`
     proof for the image's C units; `lean-c-frontend` milestone 16 (`include_c`,
     the expected record, and the typedef-name field that milestone 2
     reads). The image-level needs are milestone 8's. Compiler
     milestone 14 and frontend milestone 16 are proposed in
     kim-em/lean-verified-c-compiler#236 and kim-em/lean-c-frontend#188
     (merged) with its follow-up kim-em/lean-c-frontend#200.
     `STATUS.md` lists each under `Waiting on` until its interface is
     published, and this milestone waits for them. The compiler's move
     to v4.38.0-rc1 (kim-em/lean-verified-c-compiler#253) has merged;
     the lvcc CFrontend repin PR (to be opened), then a later repin to
     the frontend commit that completes milestone 16, are explicit
     milestone 1 dependencies, with this repository's own adoption of
     `v4.38.0-rc1` for the C-enabled workspace (its Lake toolchain and
     `core/lean-toolchain`; phase 0's pin can stay), scoped in kim-em/lean-verified-c-compiler#236
     (milestone 14, *Prerequisites*, which owns that rule).
     `asm_extern`'s move (kim-em/asm_extern#121) and the adoption rule
     for workspaces that load it (kim-em/lean-c-frontend#200, milestone
     16) apply to builds that load `asm_extern`, from milestone 5;
     milestone 1 links only C units. So is
     `lean-ffi-proofs`' `FrozenUnits` witness taking the role-tagged
     occurrence list in its kernel-checked intake equality, not only a
     driver check.
   - Exit: SipHash-1-3 and FNV-1a on a word, in C, bound to Lean
     declarations, compiled by clang, link-audited and replayed; difftest with zero
     disagreements; a fixture for each check that must fail (wrong
     prototype, a non-standard axiom, an override in a later module, a
     mismatched symbol, a tampered object, and an image whose link audit
     passes but whose source startup or invariant evidence fails) fails
     the build.
2. **Borrowed objects** (phase 2). `borrowed` classification, the
   ownership check, the typedef lint, difftest on object arguments.
   Needs: `lean-ffi-proofs` milestone 2 (layouts and the borrowed-read
   examples), and, for binding, its coverage of borrowed `ByteArray` and
   `String` inputs that live in read-only compacted regions or in the
   caller image's `static const` objects. That waits on two compiler
   changes (read-only foreign storage, and announcing image-resident
   objects; lean-ffi-proofs milestone 2, *Binding*), tracked under
   `Waiting on`, and on the checked retirement of freed block
   announcements between calls, so that a new object Lean passes at a
   freed object's address does not inherit the old allocation's
   provenance: the source lifetime update (compiler FOLLOWUP-7's
   top-level `envStep`s) for both levels, and, for milestone 8's `lvcc`
   bindings, its refinement through the compiler's IRs and the target,
   a separate deliverable in kim-em/lean-verified-c-compiler#236, so
   the source step alone does not complete the image side. The proofs can land first; the bindings, here and in
   every later milestone with such an argument, wait. Exit: FNV1a and Utf8Hash in C (both `@& ByteArray`) and
   `lean-ffi-proofs`' borrowed `String` fixture, bound and image-checked;
   the lint fires on a planted `lean_obj_arg` against an `@&` parameter.
3. **Object results** (phase 3). Owned results; difftest result
   comparison and the RC check in a counting runtime, with the
   effect-level instrumentation of the frozen units' inlined `lean.h`
   code (*Difftest*, milestone 7) from here, for quiescent runs: a hook
   at the runtime's free sees the object and its count, not which inline
   path (`lean_dec_ref_known`'s exclusive drop, say) released it.
   Milestone 7 adds only concurrent attribution. Needs:
   `lean-ffi-proofs` milestone 3, which itself waits for the compiler's
   atomics, and, for the `clang` level, Clang-compatible emission of
   the retained RC atomics: `lean_inc`'s multi-threaded branch uses a
   relaxed atomic subtract, which the frontend printer emits as GNU
   `__atomic_fetch_sub` on an `_Atomic(int) *`, a spelling the pinned
   Clang rejects; so emission Clang accepts, with a round-trip fixture of
   the retained RC code, is a dependency (a `[from verified_extern]`
   request to `lean-c-frontend`). At the `lvcc` level (milestone 8) the allocation bindings
   also wait for the trace-aware process-end outcome of
   `CImplements.toImage` (the image-level outcome carries the
   invocation's trace, so an `abort` is shown to follow a failed
   allocation; requested by `lean-ffi-proofs` from compiler milestone
   14). Exit: the `lean-ffi-proofs` milestone-3 examples with full
   entry coverage bound, image-checked and difftested; a fixture whose
   borrowed child can be MT-tagged, which milestone 3's coverage
   excludes, binds only with `lean-ffi-proofs` milestone 4's entry
   ledger and coverage proofs (milestone 4 here).
4. **Owned arguments** (phase 4). Owned classification and the full
   ownership check, and the lint on a planted `b_lean_obj_arg` against
   an owned parameter (its copy path assumes `LEAN_ABORT_ON_NONLINEAR`
   unset, *The trust story*). Needs: `lean-ffi-proofs` milestone 4 (`xorInto`
   and `reuses`), and so, at both levels, source-level evidence on
   successful return: the compiler's source theorem carries the call's
   allocator events and an allocation-complete trace on normal return,
   not only for `ends` (compiler milestone 14's first exit; a `[from
   verified_extern]` request on #236), since the `reuses` proof needs
   it. Only its transfer to the image waits for milestone 8. Since that
   trace excludes allocations a foreign call does not share (transient
   temporaries, blocks kept in a private cache) and calls to allocators
   defined in a linked unit, a path claimed allocation-free also needs
   every reachable contract to rule such allocations out (reporting one
   would need a compiler trace extension: today the trace cannot report
   a private allocation without exposing its block, #236), and its allocators to be outside the linked units (or separate
   evidence for them), at both levels. At the `lvcc` level (milestone 8), the image-checked
   no-allocation claim of `reuses` also needs the successful-return form of `CImplements.toImage` to
   carry the call's allocator events (an allocate-and-free pair leaves
   the same final heap and allocation view as an in-place call), a
   separate `[from lean-ffi-proofs]` request to compiler milestone 14,
   and an allocation-complete trace: every runtime contract the call can
   reach reports its transient allocations (`lean_nat_big_sub` can
   allocate and free inside), or the call reaches only contracts that
   cannot allocate;
   until it lands, the binding claims correctness and the benchmark
   shows the in-place path, but the image guarantee does not claim no
   allocation. Exit: `xorInto` bound, difftested with the RC check,
   and benchmarked against the compiled prototype on large arrays,
   showing the in-place path.
5. **The assembly backend.** `asm_extern` registers its `Implements`
   through the registry (Q-C), with `@[asm_extern]` as an alias, and one
   image check accepts both kinds of objects in one image. `asm_extern`
   moves to `lean-verified-c-compiler`'s Kraken pin, once that pin has
   `asm_extern`'s Kraken changes (*Ground rules*), and with it to the
   compiler's `hardwarefloat` revision, which needs `asm_extern`'s
   `FloatBridge` ported off the `X86Float` aliases that revision removes
   (kim-em/asm_extern#121 keeps the older `hardwarefloat` for that
   reason) and `asm_extern_replay`'s pin aligned, so the mixed workspace
   builds and replays (a `[from verified_extern]` request). `asm_extern`'s
   `Implements` guarantees only the low bits of a narrow result (by
   the final EmitC result type, as for C), on which a clang-built caller can rely
   as extended to 32 bits, so narrow-result assembly bindings are
   refused until `asm_extern` checks the extension or an ABI adapter
   provides it (a `[from verified_extern]` request). Exit: one executable
   with an assembly extern and a C extern,
   image-checked and replayed; `asm_extern`'s test suite passes
   unchanged except for narrow-result fixtures such as `isZero` (a
   `Bool` written only to `%al`), which an ABI adapter keeps or which
   are updated to extend their result.
6. **Shared objects** (phase 5). Externs in shared libraries for
   `precompileModules`. At the `lvcc` level (milestone 8) this needs
   `lean-verified-c-compiler` milestone 6's PIC and milestone 14's shared
   objects; the gate below applies to both levels. At the `clang` level
   too, its cross-module fixture needs `visibility("default")` (written
   or from `LEAN_EXPORT`), which the fixed source configuration refuses
   until compiler milestone 14's link interop, and its link paths use
   the compiler's checking wrapper; both are explicit blockers of this
   milestone at both levels. Lake also loads per-module
   dynamic libraries for imports within the same library
   (`Module.fetchImportLibs`). On Linux, the supported platform, these
   are load-order dependencies, not link inputs: Lake does not link a
   module library against the ones it imports (`linkDeps` is off), and
   loads them in import order, and symbols resolve across the loaded
   set. So the check covers every module library Lake builds for the
   package, with its load dependencies, not just the library as a
   whole. Cross-library calls to verified symbols are C-only in this
   milestone, since `asm_extern`'s checks reject a reserved symbol
   resolved in another component. A C entry called from another
   module's library must be dynamically visible: it is marked
   `visibility("default")` in source, or elaborated with
   `-DLEAN_EXPORTING` in its pinned manifest, since `LEAN_EXPORT` is
   empty without it and a flag given only to the object compile cannot
   change the frozen AST; the check verifies it. So the check models that
   load order and resolution, and every call to a verified symbol must
   resolve to a checked image. Lean loads plugins with `RTLD_GLOBAL`, so
   a library loaded elsewhere in the process could affect resolution.
   The whole loader scope, the host executable included (an embedding
   executable can export symbols into the global scope), must resolve
   verified symbols and their references as intended. That is a premise
   of the shared-image guarantee. The gate checks it over the
   executables and libraries Lake builds and loads for the package; an
   embedding process outside Lake must guarantee it itself. Libraries are
   gated before Lake loads them, since `Module.fetchImportLibs` loads an
   imported module's library while building the importer, before any
   separate check could run. Both library link paths go through the
   compiler's checking link wrapper (milestone 14). That wrapper's
   standalone check reads `lean-cc` unit records, which clang facet
   records are not, so at the `clang` level the wrapper runs in a mode
   that applies this repository's clang-level audit (link audit, caller
   checks and source gates) on each fresh link and restore; that mode is
   a `[from verified_extern]` request on #236 and a blocker of this
   milestone at the `clang` level. In that mode, a reference the
   library's own link leaves unresolved (on Linux a module library's
   providers can be earlier libraries in the importer's load order) is
   not a failure of the relink-resolution check: the wrapper records it
   as a provider obligation, naming the reference and the contract the
   proof assumed, and the importer gate below discharges it against the
   actual ordered load scope before loading, refusing the load if no
   provider there meets that contract. On a cache restore the inputs
   passing the audit does not show that the restored library was linked
   from them, so the restore gate relinks from the verified inputs and
   compares the result with the restored library before Lake loads it.
   #236 promises that mode, and the
   visibility interop, inside its Lean-toolchain interop exit, which also
   needs a checked PIE and a shared-library fixture; the request asks
   for them to be usable separately, and until then this milestone waits
   for that larger exit. A shared image that mixes the two
   levels needs both checks combined, on fresh links and restores; it
   is deferred to milestone 8, and this milestone rejects it. As there, the
   artifact's trace includes the checker and its inputs, and a library
   reused locally or restored from the cache is checked again before it
   is loaded. On the pinned Lake, the built-in module and library shared
   facets both link through `buildLeanSharedLibSync`, which calls
   `getLeanCc`, not a per-target wrapper, and a separate custom target
   would not intercept imports. So this milestone needs two Lake
   changes, both drafted for the human. First, interception of both
   built-in link jobs (`Module.dynlib` and `LeanLib.shared`) so they
   link through the checking wrapper and supply its verification inputs
   on a cache restore; the compiler's own fallback (milestone 14, which
   checks executables and a standalone shared-library fixture) does not
   give Lake's `precompileModules` link and load integration. Second, the importer-side
   gate below. Checking a library when it is linked or
   restored does not settle how a particular importer resolves it: Lake
   builds each importer's load list from import libraries, external
   libraries, configured dynlibs and plugins, and one unchanged library
   can appear in several such scopes. So the gate runs at the importer:
   a supported Lake hook that receives the complete ordered load scope,
   the Lean host included, and validates it before each load, on both
   shared-link paths and on every load. Both hooks are explicit
   dependencies of this milestone, as for any upstream proposal. Exit: a `precompileModules` package with a C extern,
   image-checked as a shared library, a test in which a same-library
   import loads the checked module library and calls its C entry, and
   mismatch tests, on a
   fresh link and on a cache hit, that fail before the importer loads
   the library.
7. **Threads and closures** (phase 5). Signatures with closures, and
   externs on multi-threaded objects; thunk arguments are deferred
   (below). Needs:
   `lean-ffi-proofs` milestone 5's source-level exit (the closure and
   thunk contracts, the concurrent head and its proofs, the
   relaxed-atomic RC change in a Lean release, and this repository's
   move to a release containing it, since v4.38.0-rc1's non-TSan
   `lean_internal_get_rc` still reads `m_rc` non-atomically: the frozen
   headers, callers and linked runtime all move, the certificates
   and header records the move affects are refreshed, and the producers
   loaded in the same Lake workspace (`lean-ffi-proofs`, the frontend,
   the compiler, and `asm_extern` for mixed-backend builds) have
   compatible revisions on that release, part of this gate,
   `lean-verified-c-compiler` milestone 10's concurrency theorem; a
   `[from verified_extern]` request that milestone 5 publish these
   before its image-level part), including the source-side atomic
   effects of the separately built runtime (`lean_dec_ref_cold`'s
   acquire-release final drop), which `lean-ffi-proofs` supplies as
   contracts over the compiler milestone 10 foreign-operation model
   (ordered loads, stores and RMWs), an interface compiler milestone 10
   must expose to source contracts (a `[from verified_extern]` request
   on #236) and an explicit blocker of this milestone; only their transport to machine
   events waits for milestone 8's corollary, and,
   for the closure binding, the compiler bridge for pointer-containing
   foreign storage (compiler #24) with the entry-coverage proof built on
   it: a captured heap-backed `ByteArray` is a pointer stored inside
   foreign memory, which an announcement does not give provenance.
   Milestone 10 promises a concurrency refinement theorem, not a
   concurrent `CImplements.toImage`. So the concurrent per-call corollary,
   covering Lean's relaxed RC operations, is a separate producer
   deliverable (a `[from verified_extern]` request), and threaded
   examples are not marked image-checked at the `lvcc` level (milestone
   8) until it is published. The
   first closure contracts exclude callbacks that re-enter a verified
   symbol, so bindings with closure or thunk arguments carry that
   premise (*The trust story*) until a producer result covers re-entry.
   A closure binding covers only the application cases milestone 5's
   `lean_apply_*` contracts model, whose effects before dispatch are
   theirs, not the supplied closure's (*The trust story*).
   Threaded ownership checks need the per-invocation harness
   (*Difftest*), and that harness is a dependency of this milestone.
   Most RC operations are inlined from `lean.h` into the frozen C units,
   so instrumenting only the separately built runtime cannot observe
   them. The harness instruments them by one documented transform of
   the frozen AST, applied after freezing (the transformed AST is
   compiled through the same `--emit=c` path as the `clang` facet, or
   by `lean-cc` at the `lvcc` level), at the level of effects, not
   of helper entries: each RC field write, each decision not to write
   (a sticky count) and each free in the inlined `lean.h` code is
   redirected to an instrumented operation that records the effect
   (object, old and new logical count, the path taken, the invocation)
   and does the same operation, and nothing else changes; the first
   count written into a fresh header (`lean_set_st_header` on the
   allocation paths) is a separate initialisation event carrying only
   the new count, with no read of the uninitialised field. A sticky
   skip performs no read-modify-write, so it is logged as a no-write
   event carrying the count its deciding load observed, not as a
   transition, and no atomic operation is added. On a shared
   object the old count is the one the committed atomic operation
   returns: the instrumented operation performs the same atomic
   read-modify-write, with the same memory order, and logs the
   transition it actually made, so two calls that both observed 10 log
   10→11 and 11→12, not 10→11 twice. Nested
   helpers log nothing at entry, so each transfer is recorded once, at
   its effect. The harness recomputes the transform from the proved AST
   and checks that the instrumented unit is exactly its image, so the
   AST and record of the proved unit cannot match an instrumentation
   that did something else. The instrumented objects are built in a
   separate directory, their unit records mark them instrumented, and
   the image check refuses them, so they never reach a shipped image. `lean-ffi-proofs` contracts thunks
   only when already completed, and a Lean caller can pass an unforced
   `Thunk.mk`, so an extern with a `Thunk` argument fails the
   all-input binding rule; thunk bindings wait for forcing and progress
   contracts from the producer (a `[from verified_extern]` request) and
   are not in this milestone. A closure argument is bound only
   conditionally, on the premises of *The trust story* (no re-entry, no
   promise or `external` object reachable). The milestone's concurrent
   clang audit, like milestone 8's image check, reports a concurrent
   image with a sequential-only entry as checked only with a checked
   lift of that entry's proof or concurrent safety evidence for it, and
   otherwise withholds the concurrent guarantee. Exit: an extern that applies a closure
   argument, bound conditionally, and an extern called from several threads on shared
   objects, each bound, image-checked and difftested, the threaded one
   with attributed RC effects. Per-call ownership is more than RC
   effects (a reference moved into a result field writes no count, and
   another thread can install an edge before its increment), so the
   exit claims attributed RC effects only; evidence for ownership
   transfers is open for the milestone 7 PR.

8. **The `lvcc` level.** `lean-cc` as the facet's compiler, and the
   image check's proof-to-bytes checks, for the externs of milestones
   1–7, with no change to their proofs. Needs:
   `lean-verified-c-compiler` milestone 6 (PIE; Lake links PIE, then PIC
   for milestone 6's shared objects) and milestone 14's compile-AST API,
   its AST-only image check and `CImplements.toImage`
   (kim-em/lean-verified-c-compiler#293), with the origin-aware frozen
   compile and replay interface (#293's `origins` intake kind, after the
   later repin to the frontend commit that completes milestone 16),
   since milestone 1 binds occurrence-bearing artifacts and #293's
   interim classifier can keep different definitions; this needs the
   origins, not #236's source-parity exit. The proofs are reused
   unchanged only where both levels' intakes give the same post-intake
   unit: a fixture whose system-header pruning differs (the first-exit
   intake keeps a definition whose origin it cannot establish, which
   `origins` mode prunes) is recertified over the `lvcc` unit, since
   #293's checker rejects a different post-intake list even when the
   bytes match. `FrozenUnits.intake` (kim-em/lean-ffi-proofs#9) fixes
   the units to one intake of the frozen inputs, with no mode
   parameter, so a new proof alone cannot recertify the same artifact:
   recertification needs a changed frozen artifact, the fixture
   re-frozen with the origin-bearing occurrence list, whose
   `FrozenUnits` intake equation gives the `lvcc` unit, and a new
   proof over it; that re-freeze is an explicit prerequisite of each
   recertified fixture. The frozen-path checks that
   consume recorded source facts (a written GNU case range and the
   like) protect the source-to-AST correspondence, outside the theorem,
   so #293 does not gate the `lvcc` guarantee on them: replay runs the
   checks the AST and intake inputs suffice for, and the rest follow
   when the frontend records the facts; the PIE reader's
   support for foreign TLS (compiler milestone 9), because Lake's
   default executable link contains the Lean runtime's `PT_TLS`, even for
   a scalar extern; the checked Lake PIE profile, which needs the
   modelled RELRO pages (the default Lake link puts the runtime's
   vtables in `PT_GNU_RELRO`, which the checker rejects today even in
   foreign code); the invariant-aware `toImage` that consumes
   `C.CImplementsFrom` and `StartupEstablishes` (recording and
   replaying the invariant proofs does not by itself give `toImage`'s
   call-safety premise for a unit whose entries share private state,
   so that theorem, or a checked bridge to `CImplements.toImage`, is an
   explicit dependency); `lean-ffi-proofs`' `LeanCImplements.link` and
   `.transport`, keeping the area quantifier (lean-ffi-proofs#1); a
   checked `StartupOK` proof for the linked unit list at every initial
   memory matching an `ImageStart` (`toImage`'s premise quantifies over
   them; milestone 1's source-level proof ranges over source starts,
   and its correspondence to every image placement is this milestone's
   obligation); the image-side
   trace outcome, for the externs of milestone 3 on, whose specs
   permit a process end (the scalar specs permit none), and its
   successful-return form carrying allocator events, both part of
   #293's `ImageGuarantee` and so required; the separate evidence that
   every reachable foreign contract reports or rules out otherwise
   unobserved allocations is what the fallback concerns: without it
   the exit ships `xorInto` with correctness but not its proved
   no-allocation guarantee (milestone 4's interim binding); for threaded
   externs, the concurrent per-call corollary and the concurrent
   composition (milestone 7), and `lean-ffi-proofs` milestone 5's image
   exit (allocator events attributed to the invocation, and its own
   allocation failure told from another thread's process end), which
   the corollary and source-level composition do not supply; and, for
   the mixed-level shared-library fixture, the checking wrapper's
   combined mode (both checks, with all restore inputs, #236) and the
   PIC checker's support for foreign input objects, which #236 names as
   a separate prerequisite of the mixed `.so` exit (#266's first PIC
   slice refuses foreign inputs but the authenticated CRT), and, for
   any milestone 6 example carried into this milestone whose `lvcc`
   references need load-time providers, the handoff that makes the
   importer gate's resolution of the actual ordered load scope evidence
   for the `lvcc` theorem's linking premise (a `[from verified_extern]`
   request on #236); without it, such references are excluded at the
   `lvcc` level; and, for
   the milestone 3 ByteArray map (whose `lean_alloc_sarray` keeps a
   panic-branch string literal), the compiler's verified string-literal
   lowering, which the `clang` exit does not need (it uses the
   source-only admission, `lean-ffi-proofs` milestone 3); and, for
   milestone 3's object-result fixtures, the compiler's verified
   bit-field lowering (`lean_set_st_header`'s stores) and verified
   lowering of tagged pointer–integer casts (`lean_box` in the
   small-`Nat` `Option Nat` fixture); the source exits need only their
   admission, lean-ffi-proofs#9. Exit: the milestone 1–7 examples at the
   `lvcc` level, image-checked and replayed, including a mixed image with
   one `clang` and one `lvcc` unit, and a mixed-level shared library
   that runs both checks before Lake loads it, on a fresh link and on a
   restore; the reader's minimum-level policy
   refuses a `clang` unit in a target that requires `lvcc`.

## Definition of done

- Milestones 0–8 complete with their exit criteria.
- `docs/TRUST.md` and `README.md` (how to write, prove, bind, build,
  check and ship an extern) are complete.
