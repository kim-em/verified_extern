# verified_extern: binding proved implementations to Lean declarations

## Goal

Provide `@[verified_extern spec]`: an attribute that binds a Lean
declaration to a foreign implementation that is proved to compute it. A
native Lake build with the backend's facet wired in (`verified_extern.o`
for C, `asm_extern.o` for assembly) compiles exactly the proved
implementation; a library-only build, or one with the facet missing, is
no evidence of that (*The `verified_extern.o` facet*).
A separate
image-check command then relinks, checks the linked image and writes the
copy to ship; an ordinary `lake build` executable is only object-built
(*Build levels*).

```lean
def fnv1a.prototype (b : @& ByteArray) (h : UInt64) : UInt64 := b.data.foldl fnvStep h
def fnv1a.unit := include_c "fnv1a.c" using "c.json"
theorem fnv1a.spec : LeanCImplements [fnv1a.unit] "vx_fnv1a" (LeanFnSpec.of fnv1a.prototype) := by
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

**Today, on the `c-backend` branch**, none of this is proved: C bindings
are built, link-audited and replayed against a stand-in statement
(`c/StandIn/LeanFFI.lean`, where `LeanCImplements` is `True`), so their
specs are `trivial` and say nothing about what the C computes. The
stand-in has the real statement's final shape (lean-ffi-proofs decision
18 a), `LeanCImplements units sym (LeanFnSpec.of sig f)`, where `sig` is
an explicit literal `LeanSig` of milestone 1's scalar types and the C
backend checks that it is `f`'s type, for example
`LeanCImplements [u] "vx_f" (LeanFnSpec.of ⟨[.uint64], .uint64⟩ f)`; the
example above, with an object argument, is milestone 2's. A body with
locals or internal calls is stated relative to a memory invariant,
`LeanCImplementsFrom Inv units sym spec` (lvcc #799: plain
`C.CImplements` does not hold of such bodies at the pinned lvcc; today
`Inv` is one of #799's interim `ConsBelowFn L`-style invariants), which
the backend accepts as well, under its own registration. A `From`
binding's guarantee is conditional on `Inv`: lvcc's `C.CImplementsFrom`
covers a call only if `Inv` holds in every memory the call's own
environment operations can produce (with none, the entry memory), and
re-establishes it at each handoff to the environment that `Yields` (an
external call, or an `asm` block that may access memory beyond its
operands), whether or not the contract lets the environment call back
there, and after the return. The
example's proof, the real `LeanFnSpec.of` and `c_exec` are planned; the
guarantees this plan states are the target once the stand-in is
replaced by `lean-ffi-proofs`' statement. `c-backend` is a temporary
integration branch, to be merged back into `main` once the stand-in can
be replaced. Of what that needs from `lean-verified-c-compiler`,
`C.CallInTotal` and `C.CImplements` are published (#495, `946415805`,
the #239 part) but not yet used here; `VerifiedCCLogic` and a minimal
`c_exec` (#241) are not done, and milestone 14's plan (#236) is still
open. Then `lean-ffi-proofs` defines the real `LeanCImplements` on
them, and this repository replaces the stand-in, proves the example
bindings, and merges into `main`.

There are two backends, chosen by the spec's head:
- **C:** `LeanFFI.LeanCImplements` (from `lean-ffi-proofs`), compiled by
  clang or `lean-cc`;
- **assembly:** `AsmExtern.Implements` (from `asm_extern`), assembled and
  checked as `asm_extern` does today.

This is the only layer that reads Lean's IR. It connects the explicit
ownership list of a `lean-ffi-proofs` statement to the calls Lean's
compiler actually makes.

## Components

| Package | Depends on | Provides |
|---|---|---|
| `core/` (Lake package `verified_extern_core`, library `VerifiedExtern`) | planned: `lean-ffi-proofs/core` (none today) | the attribute and its backend registry, IR-signature reading and classification, the manifest, `#extern_info`, the command form (planned), the difftest generator |
| `c/` (Lake package `verified_extern_c`, libraries `VerifiedExternC` and `VerifiedExternCTools`) | `core`, `lean-c-frontend` (Lake package `LeanCFrontend`, pinned); planned: `lean-ffi-proofs/c` (today the local stand-in library `StandIn`) | the C backend: the freeze check, the `verified_extern.o` facet, the merged image check and replay |

`core/` and `c/` are directories. Lake reuses packages by name, so each
package has a name distinct from `lean-ffi-proofs`' two. Until
`lean-ffi-proofs` publishes `LeanCImplements`, `c/` uses a stand-in
(`c/StandIn/LeanFFI.lean`, decision 9 a), in which `LeanCImplements` is
`True`: nothing is proved yet, and the C backend's checks are exercised
on trivial specs. The stand-in has the real definitions' names and
signatures (lean-ffi-proofs decision 18 a), so the C backend's decoder
needs no change when it is replaced. Replacing it still means: the
backend's import and the `StandIn` library (and CI's audit of it) become
`lean-ffi-proofs`' `c` package, the `From` fixtures' stand-in memory type
becomes lvcc's `VerifiedCC.C.Mem`, and the examples' `trivial` proofs
become real ones, under `LeanCImplementsFrom` where the body needs it
(as upstream's FNV-1a and SipHash-1-3 do). The must-fail fixtures whose
statements are false (`Reject.Undefined` binds a symbol its unit does
not define) cannot be proved at all: they move to a test-only copy of the
stand-in, under its own head and backend id, registered only by a module
the fixture libraries import and accepted by the facet and reader only
where a library opts in (planned; `c/StandIn/LeanFFI.lean`).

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
`Std` only (no Mathlib), the toolchain pin (now
`leanprover/lean4:v4.38.0-rc1` for `core/` and `c/`, which the pinned
`lean-c-frontend`'s `inline_c` needs, and `v4.37.0` for `phase0/`), no
`sorry`/`axiom`/project `@[extern]` in anything a guarantee depends on,
CI from the first implementation milestone (milestone 0) and green on
`main` from then on, and the same working practice. Changes to this `PLAN.md` and `docs/TRUST.md` wait for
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

`@[verified_extern spec] def f := f.prototype`, and, planned (not
implemented: only the attribute exists today), the command form
`verified_extern def f ... implemented_by include_c "f.c" using "c.json"
at "sym" proof by ...`, which will write the same declarations.

Checks, shared by both backends (asm_extern's `Attr.lean` checks, with
the C additions):
- `spec` is a theorem whose type's head is a registered backend's
  statement, and whose axioms are the standard three only. On
  `v4.38.0-rc1` a `module` cannot see the proofs of the theorems it
  imports, so the attribute checks the axioms it can reach and leaves
  the imported proofs' axioms to the reader, which imports every module
  at the private level and refuses any it cannot resolve.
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
function with the right ownership. For the C backend, its `LeanFnSpec`
must be `LeanFnSpec.of sig f.prototype` (lean-ffi-proofs, *The statement*;
`sig`, the explicit signature, is a literal that the backend checks is
the prototype's type; the backend reads that application syntactically,
so a spec proved to imply it cannot be bound directly today: the
implication is used to prove a theorem stated in the required shape),
whose `Pre` holds for every list of
arguments that represent Lean values. It also needs lean-ffi-proofs'
coverage proof for the actual Lean signature, at the ABI: every
supported ABI argument tuple a Lean caller can pass, with its reachable
runtime heap, satisfies the bound theorem's entry predicates, `DecodesC`
included (block extent and pointer provenance). A logical domain is not
enough: Lean has one logical NaN, but the entry predicate must accept
every NaN encoding a caller can pass. So no value a caller can pass is
outside the domain (a small-only `Nat` is), and the
result's instance represents every output. The representation must
also be the one Lean actually uses at the final IR signature: the
canonical `LeanRepr` instances of `lean-ffi-proofs` (built in, or
derived from `ctorLayoutExt`), or an instance proved to agree with them,
as `asm_extern` requires for its calling-convention instance. A
nonstandard instance could be total and still read the caller's bytes
differently. The spec must also permit no process end other than those
`LeanFnSpec.of` permits (the out-of-memory panic after a failed
allocation, a predicate on the call's trace). The attribute and the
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
C prototype, spec, inputs and their hashes, and the compiler the manifest
selects. Planned, as `#asm_extern_info` does: the build level the build
directories show. Today it reads only the stored manifest, so neither it
nor the reader's `--min-level` attests that a binding was object-built,
image-checked or replay-checked.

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

- **The freeze.** The spec's `units` are constants defined by
  lean-c-frontend's `include_c "f.c" using "M.json"` or
  `inline_c ⸨c| … ⸩ using "M.json"` (decision 13a), whose value is the
  frontend's freeze (`LeanCFrontend.Embed.Included`): the elaborated
  program, the record that pins every file it read, the manifest's path
  and the source bytes. The attribute checks only the literal's shape
  (its type, `Included.mk` around a literal record, path and bytes; the
  kernel confirms the value), not that the frontend produced it: a
  hand-built value of that shape passes the attribute and the reader
  (`Reject.Payload`). It records its identity hash: Lean's
  hash of the manifest's path, the record's literal and the source bytes
  (`UnitRecord.hash`). That hash is not cryptographic and does not cover
  the elaborated program; it binds a proof to a unit only together with
  the following checks of the facet, which alone establishes that the
  frozen payload corresponds to the source. It re-elaborates the unit with the
  pinned frontend against the expected record and requires the
  frontend's own freeze of the result to be the constant's value exactly,
  so the program proved is the one the bytes give. It checks the bytes
  compiled against the record's SHA-256 digests, requires clang's reads
  to be exactly the record's, and requires clang's preprocessed tokens
  to be the frontend's own preprocessed text (*The supported
  configuration*). The expected record is the checked-in one that
  `include_c` compares with the record of its elaboration against the
  disk (`lean-c-frontend` milestone 16, *The expected record*), written
  only by `lake exe lean-cfront-embed update` (or `update-inline`). The
  frontend's lakefile pattern (`cRecords`, below) revalidates the lookups
  and bytes whenever a compiled literal is reused. It hashes
  host headers too. The checked-in manifests share `lean-ffi-proofs`'
  header settings, `"minimalMath": true` with the elementwise builtins
  off (some must-fail fixtures deviate elsewhere, e.g. `c17`); the
  facet does not require those settings, but follows each manifest's settings
  (the frontend's header set, `lean-cfront-embed headers`, with
  `--minimal-math` for such a manifest). Under that profile `lean.h`
  includes the frontend's minimal `<math.h>` (it defines `isnan` and
  `signbit` only), which includes the C library's, read through a
  machine root and pinned like any other file. On a host whose headers
  differ, rebuilding the module that uses `include_c` fails with an
  error naming the file. `NDEBUG`
  comes from the manifest, which must define it, since a flag given only
  when generating the object cannot change a frozen AST. For the same
  reason a unit whose
  entries use `LEAN_EXPORT` gets `-DLEAN_EXPORTING` in its pinned
  elaboration manifest, or marks the entries with an explicit
  `visibility("default")` attribute in source (milestone 6).
- **The manifest** per declaration: symbol, backend, ownership list, C
  prototype, unit constants, their logical names, manifests and identity
  hashes, the compiler, and the spec's name. Planned (milestone 8, once
  the statement carries a proof configuration; the stand-in takes a
  Lean function, so there is none today): the source-model settings the
  proof assumes (effective default visibility and the other options
  `lean-verified-c-compiler` milestone 14 makes inputs of `srcOf` and
  source startup).
- **The supported configuration.** The facet, for each module with C
  bindings, checks the C backend of Lean, an x86-64 Linux target, no
  compiler-affecting environment variables, and the C flags
  (`moreLeancArgs`, `weakLeancArgs`) of every package, library and
  executable of the workspace against an allowlist. Link flags are
  different: an ordinary `lake build` link of `clang` units is not
  restricted, and only the image check refuses consumer link arguments
  and links in its own profile (*Merged image check and replay*); for
  `lvcc` units the Lake build adds best-effort guards against exporting
  links. So an ordinary `lake build` does not enforce the audited link
  profile. For each unit's manifest and preprocessing:
  - the dialect is `gnu17` (GNU C17, the extern C profile's, and
    `-std=gnu17` a pinned flag), the target `x86_64-linux`, and the
    manifest defines `NDEBUG` and rejects `bit-field-type` (GCC's types
    of bit-fields, which the frontend uses and clang does not); no
    bit-field has a type wider than `int` and a narrower width;
  - a machine root is bound locally, by `M.local.json` (a relative
    directory read from the build's working directory, by the record
    check, the elaboration and the units check alike) or a roots file,
    and searched in the manifest's order (`-isystem` for a system
    root); the record pins every file read through it, so the replay
    fails wherever the binding does not reproduce the recorded lookups
    and bytes (the C library's headers usually differ between hosts;
    `Accept.MachineRoot` binds a tracked directory and its record is
    reused from a consumer workspace);
  - no two roots at one directory, user roots before system roots, and
    every include or `__has_include` name a plain relative path;
  - clang preprocesses with the frontend's own macro command line for a
    host clang (`-undef`, its predefined macros, the manifest's macros,
    its features header), and the frontend's headers come from the
    pinned `lean-cfront-embed headers`, digest-checked;
  - clang's predefined macros under the facet's flags, on an empty
    input (`clang -dM -E`, and `__FLT_EVAL_METHOD__`, which `-dM`
    omits), against the frontend's predefined-macro set for the manifest
    (`lean-cfront-embed predefines`, lean-c-frontend#279 and #284, whose
    digest the record keeps; `--same-macros`): every macro clang lists
    is the features header's (`-dM` runs after it), with that header's
    definition and also the set's if the set has the name, or else the
    set's, with the same definition; every macro of the set is clang's;
    none the set undefines is clang's. `__FLT_EVAL_METHOD__` is checked
    by a separate `clang -E -P` expansion. Not compared: the features
    header's definitions clang lacks, and the dynamic macros and
    operators (`__FILE__`, `__has_include`, …), whose values and answers
    are compared only through the tokens and reads they produce;
  - clang's preprocessed tokens must be the frontend's, with the inert
    pragmas (`inertPragma`) dropped from both texts, wherever they came
    from, and any other pragma, `_Pragma` or `__pragma` refused; no
    universal character name, and ASCII outside literals; no builtin
    outside `clangBuiltins` (those clang and the frontend evaluate
    alike; not the `__builtin_elementwise_*` ones, which `lean.h` does
    not use with the elementwise builtins off), and no unit declaring a
    builtin's name;
  - the raw-text and snapshot scans have two levels and skip no file.
    The raw scan reads the unit and its user roots' headers strictly:
    printable ASCII, tab, newline, vertical tab and form feed only, even
    in comments and literals, no trigraph or
    `%:` digraph, no directive but the known ones (so no pragma), no
    `_Pragma`, and no query clang answers itself. It reads the
    toolchain's, the frontend's and a system root's headers at the
    system level: the same character rules except non-ASCII in
    comments, trigraphs and `%:` (and, at both levels, a comment across
    a line end inside a directive), and of the directives only line
    directives refused; what a query or pragma there changes is left to
    the checks after expansion. The snapshot scan (`sourceProblem?`)
    admits a directive only as an inert pragma on a system header's
    line. Clang's line markers are checked for consistency
    (`markerProblem?`: clang's form, a file clang read, the flag `3`
    only on a system header or `<built-in>`/`<command line>`, entries and exits matching the stack the
    markers themselves build); which file a line came from is still
    clang's word;
  - a warning of the frontend's preprocessing or elaboration fails the
    facet, as clang's do under `-Werror`, so a unit with, say, an
    enumerator outside `int` is refused;
  - `__DATE__` and `__TIME__` are refused;
  - EmitC's declarations are preprocessed apart from the unit, with no
    header: `uint*_t` and `size_t` are `#define`d to clang's
    `__UINT*_TYPE__` and `__SIZE_TYPE__`, so they declare no typedef
    that could clash with the unit's headers (trusted: that these are
    the types the Lean-generated callers' `uint*_t` and `size_t` have);
  - `lean-c-frontend` is at the pinned commit, and the packages it
    requires at the commits the workspace's `lake-manifest.json` gives
    (so a consumer's workspace decides those), with each checkout's
    files checked byte for byte against its commit's tree and no
    `assume-unchanged` or `skip-worktree` flag.
- **Compilers.** The facet compiles only the frozen extern units, each
  with the compiler its level selects (*Compilers and guarantee levels*).
  Lean-generated callers are compiled by the toolchain's
  compiler, as in `asm_extern`'s supported configuration, under its
  `LEAN_CC` restrictions. Compiling Lean-generated C with `lean-cc` is
  `lean-verified-c-compiler`'s tracker target and bootstrap test, not a
  requirement here.
- **The `verified_extern.o` facet.** For each module with C entries, a
  reader executable imports the module and reads each unit's literal,
  and checks the unit against the pinned frontend (*The freeze*, *The
  supported configuration*). At the `clang` level it compiles the
  unit's source bytes with the pinned clang flags, and records the
  object's digest with the identity hash and the record (`unit.json`).
  At the `lvcc` level, object-built (milestone 1b), clang only checks
  the unit, and the pinned `lean-cc` compiles clang's preprocessed
  snapshot of it on `lean-verified-c-compiler`'s `lvcc-compile`
  interface, writing an AST record that `lean-cc --check-ast-record`
  must accept for the object (*Compilers and guarantee levels*). At
  `lvcc` image-checked (milestone 8) it calls `lean-cc`'s
  compile-a-frozen-AST API (`lean-verified-c-compiler` milestone 14),
  which returns the object, its unit record and the AST hash; the hash
  must match the manifest.
  The objects join the library's native facets. Lake's `nativeFacets`
  gives one file per registered facet, so milestone 1 allows one frozen
  C unit per module, and the facet's file is that unit's object. More
  units per module come later, with a packaging (for example a
  relocatable aggregate, as `asm_extern` uses) that keeps each unit's
  object and record identifiable for replay; the image check and replay
  driver must then reconcile the aggregate with its members. Nothing is cached across
  builds as evidence. A dependency cannot add a facet to its consumer, so
  the consumer's lakefile wires it in, as `asm_extern`'s does
  (`module_data` and an explicit `nativeFacets` override). The setup
  also includes the frontend's lakefile pattern for every library that
  freezes a unit (`lean-c-frontend` milestone 16, *Rebuilds*): a target
  that runs the pinned `lean-cfront-embed check` on its manifests, in
  the library's `extraDepTargets`, so that a change to a C file or a
  header re-elaborates the module and a restored module is revalidated
  against its record. The recipe to follow is lean-c-frontend's
  *Rebuilds* (docs/INTERFACE.md upstream). This package's `cRecords`
  (`c/lakefile.lean`), used in the sketch below, is not portable as is:
  it is not brought into scope by the dependency, and it depends on this
  lakefile's own helpers and on `__name__` naming this package, so it
  does not work copied into a consumer's lakefile:

  ```
  module_data verified_extern.o : FilePath

  target my_c_records pkg : Unit := cRecords pkg #["MyLib/c.json"]

  lean_lib MyLib where
    extraDepTargets := #[`my_c_records]
    nativeFacets := fun shouldExport =>
      #[if shouldExport then Module.oExportFacet else Module.oFacet,
        `module.verified_extern.o]
  ```

  An executable whose root holds units gets the facet and its own
  `extraDepTargets` likewise, and its root must not be a module of a
  library. A test changes a header and checks that a cache hit is
  refused. The image check does not rely on that hook being wired in:
  it builds what the executable links, so every unit's facet runs in
  that invocation and revalidates the unit's record against the disk
  and the pinned frontend, and a consumer that omitted the hook gets a
  refusal, not a stale AST. When the facet is missing, the facet itself never runs, so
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
  image-checked means the link audit and the caller checks only
  (*Merged image check and replay*), not that the bytes are proved.

## Compilers and guarantee levels (decision 6d)

The proof obligation is the same at both levels: `LeanCImplements`, a
statement about the frozen C unit in `lean-verified-c-compiler`'s C
semantics (`C.CImplements`). The level says how the object is built and
how far the guarantee reaches.

- **`clang`** (the default). The facet compiles the frozen unit with the
  toolchain's clang at pinned flags (`-O2 -fPIC -std=gnu17`), with
  the search list and macros its manifest gives. The planned
  guarantee, once the stand-in is replaced: *the C is proved to compute
  the Lean definition*. Today a clang build, link audit and replay
  establish only that the image links the objects the facet compiled
  from the frozen units and the callers Lean compiled from the checked
  modules, with the stand-in's trivial specs. That the
  object computes what the C does is trusted (clang, at those flags, on a
  program the proof shows free of undefined behaviour; the C semantics
  agreeing with clang's x86-64 target in sizes, alignment and
  implementation-defined behaviour; clang reading the same program the
  frontend elaborated). It needs `C.CImplements` and `c_exec` from
  `lean-verified-c-compiler` milestone 14, not `toImage`, the image
  check, PIE/PIC or the startup proof.
- **`lvcc`**. The facet compiles the unit with `lean-cc`. It comes in
  two stages, by build level (decision 11):
  - *object-built* (milestone 1b, early): clang no longer generates the
    unit's code; it still checks the unit (its gate) and compiles the
    Lean-generated callers. `lean-cc`'s compile theorem
    (`compile_refines`, `compile_no_stuck`) connects the C semantics to
    the object's x86-64 code; that becomes a semantic guarantee only once
    the proof's unit is compared with the record's proof identity and the
    theorem's premises hold (below).
    The link, the loader and the Lean runtime's interaction stay
    trusted, as at the `clang` level. It needs only a stable way to
    compile one frozen unit with its record, and that theorem stated for
    the unit (kim-em/lean-verified-c-compiler#290), for units inside
    `lean-cc`'s current language slices; the facet refuses the others.
    The first part is published: `lvcc-compile` (#290 item 1, landed in
    #298), pinned at `920b53e6a` (`c/lean-cc-rev`). The facet keeps every
    check of the `clang` level, clang included as a gate that writes no
    object, and the pinned `lean-cc`, built by `scripts/lean-cc-pin.sh`
    (a trusted provisioning boundary: `docs/TRUST.md`), compiles clang's
    preprocessed snapshot of the unit, the very text the gate and the
    scans check. So `lean-cc` reads no header and evaluates no
    conditional. The snapshot may keep only line markers, no identifier
    reserved to the implementation but the keyword spellings (so no
    macro `lean-cc` predefines can expand), and no builtin but those
    both compilers give the same meaning (`lvccBuiltins`), which the unit
    may call but not declare. The code-generation flags `lean-cc` cannot
    express at the pin are recorded, not refused (decision 14a):
    stack-clash probing, the section flags and PIC, which upstream now
    supports, and `-fvisibility=hidden`, pending at
    kim-em/lean-verified-c-compiler#245. Until then the verified symbols
    have default visibility, so an `lvcc` unit is refused in a link that
    exports symbols: by the image check, authoritatively, and by
    best-effort guards in the Lake build. Nothing compares the record's
    proof identity with the unit a proof is about until the statement
    stand-in gives way to `C.CImplements` (docs/LVCC-COMPILE.md upstream,
    assumption 2). The identity comparison is necessary, not enough:
    `compile_refines`, `compile_no_stuck` and `compile_safe` are about
    whole executions of a linked image, and docs/LVCC-COMPILE.md also
    lists `LinkedFrom` (the objects link into the modelled image), the
    source units' link well-formedness, the loader and the foreign
    components' fit (`Open.LinkLoaded`), and footprint coverage, which
    this branch does not discharge: they stay assumptions (docs/TRUST.md).
    The per-call result a binding needs, carrying `C.CImplements` to the
    image (`CImplements.toImage`), does not exist yet (milestone 8).
    Removing clang's code generation is a fact of the build; verifying
    its replacement is conditional on those, and only for the AST: that
    the AST means what the C text says still rests on the frontend's
    elaboration. A call from Lean also assumes that the clang-compiled
    callers and the `lean-cc` object agree at the native ABI boundary
    (argument passing and results), which no check here compares.
  - *image-checked* (milestone 8, planned): the image check will carry
    the AST-level proof to the linked bytes through `CImplements.toImage`
    (*The trust story*); that the AST is what the C text means still rests
    on the frontend. It
    needs everything that milestone 8 lists. #290 asks for its narrow
    needs (the PIE reader accepting the runtime's foreign `PT_TLS`, PIE
    linking) to be scheduled independently of the compiler's optimisation
    milestones.

The selector:
- the option `verified_extern.compiler` (in the lakefile's Lean options,
  or `set_option`) sets the default;
- `@[verified_extern (compiler := lvcc) spec]` overrides it for one
  declaration (`clang` likewise);
- the manifest records each symbol's compiler, `#extern_info` prints it,
  and the reader can require a minimum level for a target (for example
  `lvcc` for every symbol a release executable links). Both read the
  manifest's selection only, not the build level;
- one image can mix levels. Both compilers follow the x86-64 SysV calling
  convention, so the objects link together. The image check applies the
  `lvcc` checks to the `lvcc` units and the link audit to all of them.

## Merged image check and replay

- **`lake run verified_extern_imagecheck <target>`** performs the link
  itself, as Lake would, with `lld` and the toolchain's sysroot, in the
  checked link profile of `lean-verified-c-compiler` milestone 14. That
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
  be empty: the driver refuses any consumer link argument, and derives
  the toolchain's link flags from the installation it was built with.
  It then checks:
  - the link inputs: this driver owns the audit. Today it is C-only: it
    admits Lean's caller objects, C objects only through their verified
    unit records, and an allowlist of the pinned toolchain's own
    inputs: startup objects, the Lean runtime and the system libraries,
    as `asm_extern` allows them. Allowlisted inputs are still audited:
    none may define or reference a verified symbol, and any other native
    facet (`asm_extern.o` included) is refused. Planned for milestone 5:
    admitting `asm_extern.o` and running the backends' checks
    (`asm_extern`'s own link-input audit would refuse
    `verified_extern.o`, so it is not used for mixed images). An
    executable with an assembly extern cannot use this command yet;
  - the binding of inputs to proofs: the actual linker inputs,
    selected archive members included, are reconciled with the facet's
    inventory. For each C unit the driver recomputes the digest of the
    AST it replays and compares it with the AST the binding's proof
    names, even when object and record agree with each other (in
    milestone 1, the replay recomputes the unit's identity hash from the
    replayed literal and compares it with the inventory's). The
    reader will extract the source-model settings from the bound theorem
    (`LeanCImplements`' configuration argument) and the driver compare
    them with the manifest and with the effective ones in the unit
    record, since two compilations of one AST can differ in symbol
    reachability (milestone 8: the stand-in has no such argument);
  - for C units at the `lvcc` level: `lean-cc`'s standalone image check
    against their unit records (milestone 8). At `lvcc` object-built
    (milestone 1b) the link audit runs again `lean-cc --check-ast-record`
    with the pinned `lean-cc` on each `lvcc` unit's record and object,
    and refuses a link that exports symbols with an `lvcc` unit; the
    record's `level` is always `clang`, whatever the units' compilers;
  - for every C unit: the object's digest is the one the facet recorded
    for that identity hash and record, its compiler the one its
    bindings' manifests select, and it defines no global symbol other
    than its verified ones (*Every entry into the C units is
    admitted*); at the `clang` level nothing ties its bytes to the
    proof;
  - for assembly routines: `asm_extern`'s routine checks;
  - for both: each caller object is a deterministic recompilation of its
    module's C file, and every reference to a verified symbol comes from
    a checked caller. The driver elaborates every linked module again
    from the exact artifacts of its imports and requires the same
    `.olean` parts, IR and C file, so the C the callers are recompiled
    from is Lean's output for the very `.olean` the reader checks.

  It writes the checked image and `image.json`, which records the image's
  digest and the inventory of certificates and module artifacts the check
  used, taken before the reader read them, only once every check has
  passed. Ship that copy.
- **`lake run verified_extern_replay --image <target>`** re-runs Lean's
  kernel on each certificate's closure, including the `VerifiedCCSpec`
  and `lean-ffi-proofs` definitions it mentions, in a fresh process per
  module, and checks the axioms again. It first verifies the image digest
  and the inventory in `image.json`, and replays exactly those artifacts,
  as `asm_extern`'s image replay does, against a base of the toolchain's
  modules only. A rebuild cannot then mark an old image replay-checked.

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
  count. So an owned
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
- the pinned `lean-c-frontend` code the facet runs: the record's replay
  against the disk, the re-elaboration and freeze, its headers, and its
  internal preprocessor's text, which clang's must match token for
  token, with the rules that refuse what the two could read differently
  (pragmas, builtins, bit-fields, universal character names);
- at `lvcc` object-built, the pinned `lean-cc` as built by its trusted
  installer, the snapshot rule and the flags it cannot express;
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

None of this holds on the `c-backend` branch today (the stand-in); it is
the planned guarantee.

At the `lvcc` level, for an image-checked build (milestone 8, planned),
it adds: *and `lean-cc`'s correctness theorem carries that proof to the
bytes linked into the executable*, so the C semantics and the compiler
leave the trusted base, and so does the frontend's elaboration for a
claim about the AST (a claim about the C text still trusts it); the
trusted base then holds the components above,
`lean-ffi-proofs`' trusted definitions and
`lean-verified-c-compiler`'s trusted base. The rest of this section is
about the `lvcc` level.

`CImplements.toImage` (planned) has premises, and `docs/TRUST.md` says which of
them this repository establishes and which remain assumptions.
- **Established** (by the planned milestone 8 checks; none of these is
  established today):
  - the linked image is the one the theorem talks about (the image
    check);
  - every reference to a verified symbol comes from a checked caller
    (the reader and the audit);
  - each call's ownership and C prototype match the proof;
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
    preservation and startup proofs;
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
  - stack exhaustion stays a possible witnessed fault, unless a
    stack-bound certificate is proved;
  - until milestone 7, no other thread acts during a call. The proofs
    are sequential. An argument tagged multi-threaded is covered, but
    concurrent interference during the call is not, until the
    concurrent corollary is published. From milestone 7 the narrower
    premise of `lean-ffi-proofs` milestone 5 replaces it: on the objects
    reachable from the call's references, other threads change only RC
    fields, by the modelled primitives, preserve the global count
    invariant and free none of them, and the extern touches RC fields
    only through those primitives. The concurrent compiler corollary
    does not extend the guarantee to arbitrary concurrent heap changes;
  - closures and thunks passed to an extern do not re-enter a verified
    symbol when applied or forced, as `lean-ffi-proofs`' first closure
    contracts require (milestone 7), until a producer result covers
    re-entry.

## Coordination

- **Producers:** `lean-ffi-proofs` (`core`, `c`),
  `lean-verified-c-compiler` (milestone 14: `C.CImplements` and `c_exec`
  for the `clang` level, and for the `lvcc` level the compile-AST API, the
  standalone image check, `toImage`, `lean-cc` as Lake's compiler;
  milestone 6),
  `lean-c-frontend` (milestone 16), and `asm_extern` (its backend, per
  Q-C).
- Requests follow the companion plans' *Coordination* rules, titled
  `[from verified_extern] ...`. One such request asks
  `lean-verified-c-compiler` to publish milestone 14's C-level part
  (`C.CImplements`, `CallInTotal`, `c_exec`) before `toImage` and the
  image check, since the `clang` level and `lean-ffi-proofs` milestone 1
  need only that part.
- **Expected dependencies.** The companion plans' dependency table has
  this row for the work this repository consumes:

  | Consumer milestone | Needs |
  |---|---|
  | `lean-verified-c-compiler` 14 | `lean-c-frontend` 16 |

## Milestones

Milestones 1–7 are at the `clang` level, where *image-checked* for a C
unit means the link audit and caller checks. Milestone 1b adds `lvcc`
object-built for the units `lean-cc` compiles, and milestone 8 the `lvcc`
level image-checked for all of them.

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
   - Needs: `lean-ffi-proofs` milestone 1, with `LeanFnSpec.of` and its
     coverage proofs; `lean-verified-c-compiler` milestone 14's C-level
     part (`C.CImplements`, `CallInTotal`, `c_exec`); `lean-c-frontend`
     milestone 16 (`include_c`, the expected record, and the typedef-name
     field that milestone 2 reads). The frontend's part is published:
     `include_c` and `inline_c` with the expected record
     (kim-em/lean-c-frontend#271, #272), the predefined-macro set (#279,
     #284) and the minimal `<math.h>` (#296, #299), pinned at
     `85c8b066b`, and the typedef-name field (#193). Compiler milestone 14 is proposed in
     kim-em/lean-verified-c-compiler#236. `STATUS.md` lists each under
     `Waiting on` until its interface is published, and this milestone
     waits for them. Until then the `c` part is built on the statement
     stand-in (decision 9 a), whose specs are trivial: it checks the
     plumbing, and proves nothing.
   - Exit: SipHash-1-3 and FNV-1a on a word, in C, bound to Lean
     declarations, compiled by clang, link-audited and replayed; difftest with zero
     disagreements; a fixture for each check that must fail (wrong
     prototype, a non-standard axiom, an override in a later module, a
     mismatched symbol, a tampered object) fails the build.
1b. **The `lvcc` compiler, object-built** (decision 11). `(compiler :=
   lvcc)` makes the facet compile the unit with `lean-cc` instead of
   clang, for units inside `lean-cc`'s current language slices, with no
   change to their proofs. The manifest, `#extern_info` and the reader's
   minimum level record the selection as before (not the build level); *image-checked* at `lvcc` stays
   milestone 8. Needs: from `lean-verified-c-compiler`, a stable way to
   compile one frozen unit and get the object with a record tying it to
   the AST, and `compile_refines`/`compile_no_stuck` stated for that unit
   in the C semantics `C.CImplements` uses (kim-em/lean-verified-c-compiler#290).
   Both are published: `lvcc-compile` (#298), pinned (`c/lean-cc-rev`),
   whose docs/LVCC-COMPILE.md identifies the post-intake unit and states
   what the existing whole-execution theorems `compile_refines` and
   `compile_no_stuck` give for it. What waits is the integration with a
   real binding proof: the real statement, and the comparison of the
   record's proof identity with the proof's unit. The per-call bridge
   (`CImplements.toImage`) is milestone 8. `lean-cc` compiles clang's checked snapshot of the unit
   (*Compilers and guarantee levels*); an `lvcc` unit is for executables
   only until the pin has PIC, and lives in a library whose archive is
   not built, since an archive cannot record how it will be linked.
   Exit: the milestone 1 examples built with `lean-cc`, difftested with
   zero disagreements, in a mixed image with a `clang` unit; a unit
   outside `lean-cc`'s slices is refused with an error naming the
   construct.
2. **Borrowed objects** (phase 2). `borrowed` classification, the
   ownership check, the typedef lint, difftest on object arguments.
   Needs: `lean-ffi-proofs` milestone 2 (layouts and the borrowed-read
   examples). Exit: FNV1a and Utf8Hash in C, bound and image-checked;
   the lint fires on a planted `lean_obj_arg` against an `@&` parameter.
3. **Object results** (phase 3). Owned results; difftest result
   comparison and the RC check in a counting runtime. Needs:
   `lean-ffi-proofs` milestone 3, which itself waits for the compiler's
   atomics. Exit: the `lean-ffi-proofs` milestone-3 examples bound,
   image-checked and difftested.
4. **Owned arguments** (phase 4). Owned classification and the full
   ownership check, and the lint on a planted `b_lean_obj_arg` against
   an owned parameter (its copy path assumes `LEAN_ABORT_ON_NONLINEAR`
   unset, *The trust story*). Needs: `lean-ffi-proofs` milestone 4 (`xorInto`
   and `reuses`). Exit: `xorInto` bound, difftested with the RC check,
   and benchmarked against the compiled prototype on large arrays,
   showing the in-place path.
5. **The assembly backend.** `asm_extern` registers its `Implements`
   through the registry (Q-C), with `@[asm_extern]` as an alias, and one
   image check accepts both kinds of objects in one image. `asm_extern`
   moves to `lean-verified-c-compiler`'s Kraken pin, once that pin has
   `asm_extern`'s Kraken changes (*Ground rules*). Exit: one executable
   with an assembly extern and a C extern,
   image-checked and replayed; `asm_extern`'s test suite passes
   unchanged.
6. **Shared objects** (phase 5). Externs in shared libraries for
   `precompileModules`. At the `lvcc` level (milestone 8) this needs
   `lean-verified-c-compiler` milestone 6's PIC and milestone 14's shared
   objects; the gate below applies to both levels. Lake also loads per-module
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
   compiler's checking link wrapper (milestone 14). As there, the
   artifact's trace includes the checker and its inputs, and a library
   reused locally or restored from the cache is checked again before it
   is loaded. On the pinned Lake, the built-in module and library shared
   facets both link through `buildLeanSharedLibSync`, which calls
   `getLeanCc`, not a per-target wrapper, and a separate custom target
   would not intercept imports. So this milestone needs two Lake
   changes, both drafted for the human. First, interception of both
   built-in link jobs (`Module.dynlib` and `LeanLib.shared`) so they
   link through the checking wrapper and supply its verification inputs
   on a cache restore; the compiler's own fallback (an executable-only
   exit, milestone 14) does not give this. Second, the importer-side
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
   `lean-ffi-proofs` milestone 5 (the closure and thunk contracts, the
   relaxed-atomic RC change in a Lean release,
   `lean-verified-c-compiler` milestone 10's concurrency theorem).
   Milestone 10 promises a concurrency refinement theorem, not a
   concurrent `CImplements.toImage`. So the concurrent per-call corollary,
   covering Lean's relaxed RC operations, is a separate producer
   deliverable (a `[from verified_extern]` request), and threaded
   examples are not marked image-checked at the `lvcc` level (milestone
   8) until it is published. The
   first closure contracts exclude callbacks that re-enter a verified
   symbol, so bindings with closure or thunk arguments carry that
   premise (*The trust story*) until a producer result covers re-entry.
   Threaded ownership checks need the per-invocation harness
   (*Difftest*), and that harness is a dependency of this milestone.
   Most RC operations are inlined from `lean.h` into the frozen C units,
   so instrumenting only the separately built runtime cannot observe
   them; the harness instruments those inlined operations too (an
   instrumented build of the frozen units, compared with the proved
   ones by their AST and record). `lean-ffi-proofs` contracts thunks
   only when already completed, and a Lean caller can pass an unforced
   `Thunk.mk`, so an extern with a `Thunk` argument fails the
   all-input binding rule; thunk bindings wait for forcing and progress
   contracts from the producer (a `[from verified_extern]` request) and
   are not in this milestone. Exit: an extern that applies a closure
   argument, and an extern called from several threads on shared
   objects, each bound, image-checked and difftested, the threaded one
   with per-call ownership.

8. **The `lvcc` level, image-checked.** The image check's proof-to-bytes
   checks for `lean-cc`'s units, for the externs of milestones
   1–7, with no change to their proofs. Needs:
   `lean-verified-c-compiler` milestone 6 (PIE; Lake links PIE, then PIC
   for milestone 6's shared objects) and milestone 14's compile-AST API,
   its AST-only image check and `CImplements.toImage`; the PIE reader's
   support for foreign TLS (compiler milestone 9), because Lake's
   default executable link contains the Lean runtime's `PT_TLS`, even for
   a scalar extern; `lean-ffi-proofs`' `LeanCImplements.link` and
   `.transport` (lean-ffi-proofs#1); a checked `StartupOK` proof for the
   linked unit list; for threaded externs, the concurrent per-call
   corollary (milestone 7). Exit: the milestone 1–7 examples at the
   `lvcc` level, image-checked and replayed, including a mixed image with
   one `clang` and one `lvcc` unit; the reader's minimum-level policy
   refuses a `clang` unit in a target that requires `lvcc`.

## Definition of done

- Milestones 0–8, 1b included, complete with their exit criteria.
- `docs/TRUST.md` and `README.md` (how to write, prove, bind, build,
  check and ship an extern) are complete.
