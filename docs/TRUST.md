# What verified_extern trusts

A draft for review (PLAN.md, *The trust story*). It lists what exists so far: milestone 0, the
backend-independent part of `core`, and the C backend (`VerifiedExternC`) at the `clang` level and
at the `lvcc` level object-built (milestones 1 and 1b), with its link audit and replay.

**Nothing is proved yet.** The C backend's statement is a stand-in: `c/StandIn/LeanFFI.lean`
defines `LeanFFI.LeanCImplements` as `True`, until `lean-ffi-proofs` publishes the real one (its
milestone 1; decision 9 a). The stand-in has the real one's final shape (lean-ffi-proofs decision
18 a), `LeanCImplements units sym (LeanFnSpec.of sig f)`, and the backend decodes it as it will the
real one (an explicit literal signature `sig`, checked against `f`'s type), but its
`LeanFnSpec.of` specifies nothing. The decoder needs no change at the swap; the imports, the
fixtures' stand-in memory type and every proof do.

**`LeanCImplementsFrom`: an assumption the binding's user takes on.** The backend also accepts
`LeanCImplementsFrom Inv units sym spec` (manifests record the backend `VerifiedExternC.cFrom`),
which is the statement relative to the memory invariant `Inv`. Once real, it covers a call only
when `Inv` holds in every memory the call's own environment operations can produce, not merely
in the memory before them: lvcc's `C.CImplementsFrom` (at `00d3b2ff`) assumes
`∀ m₁, m.EnvOps E.imageArea ops m₁ → Inv m₁` of the waiting memory `m` and the `ops` of the
call's `callIn` (upstream's `LeanCImplementsFrom` passes `Mem.EnvClosed ∧ Inv`); with no
operations, that is the entry memory. It re-establishes `Inv` (`KeepsInv`) at each handoff to the
environment inside the invocation that `Yields`: an external call, or an `asm` block that may
access memory beyond its operands (nested callbacks' handoffs included), whether or not the
environment's contract permits a callback there. So it is kept at the external calls of
upstream's milestone-1 `LeanEnv`, whose contract forbids every callback. It is also
re-established after the invocation's return. Nothing in
verified_extern checks the entry condition on `Inv` when Lean code calls the binding: the backend reads `Inv` as
any term of its type and constrains it no further.
So a `From` binding's guarantee is conditional, and `Inv` is an assumption that whoever uses the
binding takes on. Today these are lvcc #799's interim invariants (`ConsBelowFn L`-style, of the
link `L`), needed because plain `C.CImplements` does not hold of bodies with locals or internal
calls at the pinned lvcc. Every C binding's spec is proved by `trivial`, so a C binding says
nothing yet about what its C computes. The C backend's entries below describe the checks that will
carry the guarantee once the statement is real, and what each of them trusts.

## Not trusted

- **Specs and their proofs.** Lean's kernel checks them. The attribute requires the standard three
  axioms and that kernel checking is on, and the reader checks the axioms again. On
  `v4.38.0-rc1` a `module` cannot see the proofs of the theorems it imports, so the attribute
  refuses the axioms it can reach and leaves the rest to the reader, which imports every module at
  the private level and refuses a spec whose axioms are not standard or cannot be resolved.
  Neither can tell whether an imported `.olean` was produced with kernel checking off
  (`debug.skipKernelTC` in an earlier module). That is the replay's job (*The link audit and the
  replay*): it re-runs the kernel on each certificate's closure in a fresh process. A binding that
  is object-built or image-checked, but not replay-checked, trusts the `.olean` files it was built
  from.
- **`lean-cc` and `normalise.sh`, in milestone 0.** The proof (`phase0/Phase0/Mix.lean`) is about
  the normalised assembly itself, read by `include_asm`. Whatever produced that file, the image
  check compares the linked bytes with the proved program. A wrong export step gives a failed proof
  or a failed check, never a wrong guarantee.
- **The test backend** (`core/tests/VerifiedExternTests/TestBackend.lean`). No library module
  registers it. Its id is not one the reader is given outside the tests.
- **Clang's preprocessed tokens of the unit**, at both levels. They must be the frontend's own
  (*The units*), so a difference fails the build: the comparison is trusted, not the unit's token
  stream clang emits. The comparison covers the unit's pass only: EmitC's declarations, which the
  facet preprocesses apart and puts before the unit in the snapshot that clang's gate and either
  compiler read, are not compared, so clang's preprocessing of those ABI declarations stays
  trusted at both levels.
  Clang's account of where the text came from is still trusted: its dependency file, which the
  facet compares with the record's reads, and its line markers, which say which file each line
  came from and so at which level the scans read it; they are checked against the include
  structure and the read set, not beyond (*The units*).
- **The consumer's link flags and Lake's link, for an image-checked claim.** The image check
  refuses any consumer link argument, derives the toolchain's link flags itself, and links the
  image it records itself. An ordinary `lake build` link is not so restricted: for `clang` units
  nothing checks its link flags, and for `lvcc` units only the best-effort guards below do.
- **The missing-facet diagnosis** (`verified_extern.facetcheck`). It only makes the error early and
  readable; the image check requires every linked module with C bindings to have its unit object
  linked.

## Trusted: this repository

These could wrongly accept.

- **The attribute** (`core/VerifiedExtern/Attr.lean`), for:
  - the shared checks: the prototype, the spec's kind and axioms, the absence of compiler overrides,
    symbol hygiene and uniqueness, the platform premise, and the ownership check against what the
    backend reports;
  - registering exactly the backend's symbol as `@[extern]`;
  - recording the manifest, including each symbol's compiler (`(compiler := …)`, or the option
    `verified_extern.compiler`).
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
  - `Sig.cPrototype`, which mirrors EmitC's `emitFnDeclAux` (written against
    `leanprover/lean4:v4.37.0`). CI checks the tests' prototypes against EmitC's output on the
    pinned toolchain, now `v4.38.0-rc1` (`scripts/check-emitc-prototypes.sh`), but that is a test,
    not a proof.
- **The reader** (`core/VerifiedExternTools/Reader.lean`) and each backend's validator. The reader
  imports the compiled modules and re-checks every manifest of the imported closure against the
  final environment:
  - the extern entry;
  - overrides, including `@[csimp]` read from the modules' stored entries, and `@[macro_inline]`;
  - the spec, through the validator;
  - the spec's axioms, which it collects at the private level (above);
  - the final IR signature and C prototype;
  - symbol clashes with any `standard` or `inline` extern or `export`;
  - with `--min-level lvcc`, that every binding's manifest selects `lvcc`.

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
- **The C backend's code**: its statement decoder and validator, the `verified_extern.o` facet, the
  unit tool, the image check and the replay, step by step in *The C backend* below.

## Trusted: Lean

- **The compiler's signature.** The attribute classifies the signature that `compileDecls` gives
  `f` in a scratch environment where `f` is already the extern. It trusts that the real
  compilation gives the same one; the reader checks the final signature.
- **The extern registration.** It trusts that an `@[extern "sym"]` (`standard all`) declaration
  makes every compiled call of `f` a call of the C symbol `sym`, with the IR signature's types and
  borrow flags, and that EmitC declares `sym` as `Sig.cPrototype` says.
- **The kernel and `collectAxioms`**, and the kernel's replay (`Kernel.Environment.replay`, as the
  toolchain's `leanchecker` uses it).
- **The toolchain's own modules**, which the replay takes as its base and does not replay.
- **Lake**, where the C backend reads its configuration: the artifacts it fetched for a build (the
  facet and the image check import exactly those), which modules and objects an executable links,
  the build keys the `lvcc` fetch check reads, and its build of `lean-cfront-embed` and of the
  frontend code linked into the unit tool from the checkout that was checked (*The units*).
- **The toolchain's clang** compiling the Lean-generated callers, at every level, as in
  `asm_extern`'s supported configuration.

## Trusted: milestone 0 (`asm_extern`)

Everything on `asm_extern`'s own trust list at the pinned commit (`d071f4c`): `include_asm`'s
reading of the file, Kraken's x86-64 model, the emitter, the object check (with LLVM 15's
disassembler and GNU `as`), the image check and replay, `lld` and the dynamic loader.

## The C backend

The C backend has two compilers, and `lvcc` two stages (PLAN.md, *Compilers and guarantee levels*,
decision 11), with one proof (`LeanCImplements`, in `lean-verified-c-compiler`'s C semantics) and
different trusted bases. Built so far, on the statement stand-in: the `clang` level and `lvcc`
object-built (milestone 1b), with the link audit and replay for both; `lvcc` image-checked is
milestone 8.

### The units (both compilers)

A C unit is lean-c-frontend's own (decision 13a): `include_c "f.c" using "c.json"` or
`inline_c ⸨c| … ⸩ using "c.json"`, at lean-c-frontend `85c8b066b`. Its value is the frontend's
freeze: the elaborated program, the record that pins every file it read, the manifest's path and
the source bytes.

- **The identity hash** (`UnitRecord.hash`, `c/VerifiedExternC/Statement.lean`). The manifest, the
  facet's `unit.json`, the image check and the replay compare units by Lean's hash of the
  manifest's path, the record's literal and the source bytes. It is not cryptographic, and does not
  cover the elaborated program. It binds a proof to a unit only together with the kernel-checked
  literal, the re-elaboration and the facet's SHA-256 checks of the bytes against the record.
- **Re-elaboration against the frozen literal.** The unit tool (`verified_extern_c_units`)
  elaborates each unit again with the pinned frontend (`Pinned.run`, or `Pinned.runInline` on the
  frozen bytes) against the expected record (`checkRun`), and requires the frontend's own freeze of
  the result (`freezeLit`) to be the constant's value exactly. So the program a proof is about is
  the one these bytes give, as the pinned frontend elaborates them. Trusted: the pinned frontend's
  elaboration and freeze, and the decoder of the literal's shape (`Statement.decode`, which names
  the frontend's constants without importing them).
- **Clang's dependency file and line markers.** The read-set check trusts clang's `-MD` output to
  list every file it read, and the source scan (`sourceProblem?`) trusts its line markers to say
  which file each line came from. `markerProblem?` checks the markers for consistency, not
  provenance: each is in clang's form and names a file clang read (or `<stdin>`, `<built-in>`,
  `<command line>`), only a system header (the toolchain's, the frontend's, or one read through a
  system root) or `<built-in>` and `<command line>` (system level for both checks) has the flag
  `3` (`Reject.SysHeaderPragma`), and files are entered and left only by
  the flags `1` and `2`, matching the include stack those same markers build. Nothing independent
  of clang (such as the frontend's include trace) is compared with them, so clang's attribution of
  lines to files stays trusted; the raw scan's refusal of line directives is what keeps a header
  from forging it (`Reject.SysImpersonate` fails there, at its `#1`). Neither is checked by the
  token comparison.
- **The record against the disk.** The manifest, found through `Included.manifestPath` and not
  through a symlink, must be the one the record was made with; the record must be the expected one
  checked in beside it, written only by `lean-cfront-embed update` (`update-inline`); and the pinned
  frontend's replay of that record against the disk must observe it again. Clang's dependency list
  of the unit must be exactly the record's reads, by SHA-256, each through the innermost root that
  holds it.
- **The same tokens** (`verified_extern_c_units --same-tokens`). Clang's preprocessed unit must be
  the frontend's own preprocessed text (`InternalCpp.runPure` on the run's recorded environment,
  which `checkRun` shows elaborates to the frozen program): the same preprocessing tokens, spellings
  included. Line markers are skipped, and so are the inert pragmas (`inertPragma`: `once`,
  `GCC`/`clang diagnostic push`/`pop`/`ignored "-W…"`, `clang deprecated(<macro>)`), on both sides
  and whatever file they came from, since clang does not print all of them; their origin is checked
  only on clang's side, by the snapshot scan, which admits them on a system header's lines. This closes
  the predefined-macro, `__has_*`, manifest-alias and token-pasting divergences. Trusted: the
  comparison, and the frontend's internal preprocessor.
- **The frontend's own macro command line.** Clang preprocesses with the arguments lean-c-frontend's
  external preprocessor gives a host clang (`ExternalCpp.probeChecked`, `cppArgs`): `-undef`, its
  predefined macros, the manifest's macros and its features header. Clang's predefined macros under
  the facet's flags, on an empty unit (`clang -dM -E`, and the expansion of `__FLT_EVAL_METHOD__`,
  which `-dM` omits), are compared with the frontend's predefined-macro set for the manifest
  (`lean-cfront-embed predefines`, lean-c-frontend#279 and #284, whose SHA-256 the record keeps;
  `--same-macros`, `macrosProblem?`): every macro clang lists (`-dM` runs after the forced features
  header) is, if the features header defines it, one of that header's definitions and also the
  set's if the set has the name, and otherwise the set's with the same definition (parameter
  spacing normalised); every macro of
  the set is clang's, and no macro the set undefines is clang's (`Reject.PredefModule`,
  `Reject.ExplicitUndef`). Not compared: a features-header definition clang lacks, the macro state
  after any header has run, and the dynamic macros and operators (`__FILE__`, `__has_include`, …),
  which neither side lists. Trusted: `clang -dM -E` listing clang's predefined macros, the separate
  `clang -E -P` expansion of `__FLT_EVAL_METHOD__`, and the comparison; the token comparison stays the end-to-end check for anything that reaches the unit's
  tokens.
- **The pinned and hashed frontend checkout** (`frontendRev`, the target `frontend_checkout`, once
  per build). The workspace's `LeanCFrontend` must be at the pinned commit, and every file of that
  commit's tree must be a regular file of the checkout whose bytes (`git hash-object --no-filters`)
  have the tree's blob hash, with no `assume-unchanged` or `skip-worktree` flag, no symlink or
  submodule, and no untracked file git does not ignore. Its dependency `hardwarefloat` gets the same
  check at the commit the workspace's `lake-manifest.json` gives, not one this package pins, so a
  consumer's workspace decides that revision. Trusted: git, and Lake building the frontend from those
  files.
- **Hashing the unit's files.** These are separate observations, with the host's `sha256sum`: the
  frontend headers are hashed when written, before the first pass; the files clang read are hashed
  after it (`checkReads`); the raw scan reads each header's bytes again, and after a second pass
  (whose output and dependency list must equal the first's) those scanned bytes are compared with a
  third read. No check ties the hashed bytes to the scanned ones, so an edit between the two that
  leaves the preprocessed output unchanged goes unseen. Trusted: `sha256sum`, and that the unit's
  files do not change during the facet's run.
- **The frontend's headers** are written by the pinned `lean-cfront-embed headers`, and each must
  have the digest it printed and the record's.
- **The pinned configuration.** Every manifest must give `gnu17` (`-std=gnu17` is a pinned flag),
  `x86_64-linux`, `NDEBUG` (the facet adds no `-DNDEBUG` of its own: it comes from the manifest,
  which must define it) and `"reject": ["bit-field-type"]`. The math and elementwise settings are
  not required: the facet follows the manifest's (its frontend headers, `headers --minimal-math` for
  a `minimalMath` manifest; the macro command line). The checked-in manifests all share
  `lean-ffi-proofs`' header settings, `"minimalMath": true` with the elementwise builtins off (some
  must-fail fixtures deviate elsewhere: `Reject/c17.json`, `Reject/nobf.json`). No two roots
  may be one directory, user roots precede system roots, and every include or `__has_include` name
  is a plain relative path. A machine root, such as the C library's `usr`, is bound locally by
  `M.local.json` (a relative directory read from the build's working directory) or a roots file,
  and every file read through it is pinned in the record like any other. So the record replays
  wherever the binding reproduces its lookups and bytes, and fails where they differ, as the C
  library's headers usually do between hosts (`Accept.MachineRoot` binds a tracked directory, and
  its record is reused from a consumer workspace).
- **Refusals**, each a rule trusted to cover what it names:
  - `__DATE__`, `__TIME__` and `__TIMESTAMP__` (`-Wdate-time -Werror`);
  - pragmas: none in a unit or its user roots' headers, not even `once`, and no `_Pragma` or
    `__pragma` in their raw text; none but the inert ones above in either preprocessed text, so a
    `_Pragma` that a system header's macro leaves is refused there;
  - builtins: every builtin name in clang's text is one of `clangBuiltins` (`lvccBuiltins` and those
    `lean.h`'s inline functions call: `__builtin_memcpy`, `__c11_atomic_fetch_sub`, and
    `__builtin_expect` only as
    `__builtin_expect(…, <decimal literal>)`; with the elementwise builtins off, `lean.h` takes its
    fallbacks for the `__builtin_elementwise_*` minimum and maximum; they are not in
    `clangBuiltins`, so a unit whose preprocessed text calls one is refused here; the check reads
    the tokens, not the manifest's setting), and no unit declares a builtin's name or uses one as a label (clang's AST). **`clangBuiltins` is trusted to list only builtins that clang and the
    pinned frontend give the same meaning**; it was taken by reading the frontend's
    `Elab/Body.lean` at the pin, and must be read again when the pin moves;
  - bit-fields: GCC's types of bit-fields (the `bit-field-type` profile), and any bit-field whose
    type is wider than `int` with a narrower width (`wideBitField?`: the frontend computes at the
    field's width, clang at its type's);
  - universal character names, and characters outside ASCII outside literals;
  - queries clang answers itself (`__has_attribute`, `__COUNTER__`, …), in the raw text of the unit
    and its user roots' headers too;
  - the raw scans (`lexProblem?`, `queryProblem?`) have two levels and skip no file. The unit and
    its user roots' headers are read strictly: printable ASCII, tab, newline, vertical tab and form feed only, even in comments
    and literals
    (the token check's "ASCII outside literals" above is the weaker rule on the preprocessed text),
    no trigraph or `%:` digraph (the scan refuses that spelling of `#`, not every digraph), no
    directive but the known ones, no `_Pragma`, and no query clang answers itself. The toolchain's,
    the frontend's and a system root's headers (for the lexical and snapshot scans, a file read
    only through a root with the manifest's `system` flag, or whose real path is under the Lean
    sysroot or the frontend's header directory, whatever its root; the raw query scan goes by the
    logical root's flag alone) are read at the system level (glibc's `sys/cdefs.h` asks
    `__has_attribute` and spells `_Pragma` in macros): NUL, carriage returns, other control
    characters, non-ASCII characters outside a comment, trigraphs, `%:`, a comment across a line end
    inside a directive, and line directives are
    refused there, with lines spliced as clang splices them, and a query or pragma there is left to
    the checks after expansion. The argument (at `VerifiedExternC.Units.systemRoot`) is that
    whatever such a query or pragma changes in what clang compiles reaches the compared tokens, the
    read set (compared as real paths and SHA-256s, not as an order or a count of reads) or the
    pragmas left in the text; what it changes otherwise (macro state that never reaches a token,
    the order of includes) is not compared, and is trusted to change nothing clang compiles, since
    clang compiles its preprocessed text, the text compared. The predefined-macro check does not
    help here: it runs on an empty input. Their snapshot lines are still scanned. Trusted: that
    argument (`Reject.SysNul`, `Reject.SysSplice`, `Reject.SysApostrophe`, `Reject.SysNonAscii`,
    `Reject.SysQueryRead`);
  - warnings of the frontend's preprocessing or elaboration, as clang's under `-Werror`, also in a
    system header, where clang keeps quiet (`Reject.SysWarning`; `Reject.WideEnum`, an enumerator
    outside `int`).
- **The implementation-defined choices** were compared, by reading the frontend's `x86_64-linux`
  target and its GCC rules, and checked to agree with clang's: plain `char`, `wchar_t`, enumeration
  types, structure layout (`packed`, `aligned`, `_Alignas`), `long double`, integer conversions and
  right shifts of negative values. `Accept.ImplChoices` asserts each with `_Static_assert`, which both
  compilers check. Trusted: that comparison, for every choice a unit can depend on.
- **`lean.h`.** EmitC's declarations of the bound symbols are preprocessed apart from the unit, with
  no header and clang's own macros, never with `lean.h` or the manifest's roots or macros: `uint8_t`
  … `uint64_t` and `size_t` are `#define`d to clang's `__UINT8_TYPE__` … `__UINT64_TYPE__` and
  `__SIZE_TYPE__`, so they declare no typedef that could clash with the unit's headers. Trusted, at
  both levels: that those macros are the types the Lean-generated callers' `uint*_t` and `size_t`
  have (their `<stdint.h>` and `<stddef.h>`, the toolchain clang's, typedef them so); the prototype
  test (`scripts/check-emitc-prototypes.sh`) compares declaration text, not resolved types. A
  `clang` unit reaches `lean.h` through a root of its manifest; nothing requires a particular one.
  In the fixtures it is the toolchain root `lean`, and under `lean-ffi-proofs`' profile `lean.h`
  includes the frontend's minimal `<math.h>`, and through it the C library's under a machine root
  (`CGlibc`, `c/tests/Glibc/lean.json`). `Glibc.LeanHeader` and `Glibc.Fnv1a` (`lean-ffi-proofs`'
  FNV-1a) must build, in scripts/c-backend.sh's disposable copy, with the C library bound there and
  their records written for that host's headers; the script checks that each object defines its
  symbol, and does not run them. There is no `lean.h` ban for `lvcc`: the snapshot rule below
  judges the snapshot, whatever headers produced it. With the fixtures' headers, `lean.h` leaves
  `__clang_max_align_nonce1` (clang's `__stddef_max_align_t.h`) in it, and `Glibc.LvccLeanHeader`
  is refused there; another header configuration is judged by its own snapshot.

### The `clang` level

The facet compiles the declarations' output followed by the unit's, byte for byte, with the
toolchain's clang at the pinned flags (`-O2 -fPIC -std=gnu17`, the warning policy and `-Werror`),
in a cleared environment.

- Trusted: clang at those flags, on a program the proof shows free of undefined behaviour; the C
  semantics agreeing with clang's x86-64 target beyond the choices checked above; clang parsing the
  same tokens as the frontend into the same program.
- Checked, not trusted: the object's symbol table, read from the ELF file itself by the facet's
  own reader (`readElf` and `objectProblem?` in `c/lakefile.lean`, trusted; the image check uses
  `c/VerifiedExternCTools/Elf.lean`): the global definitions are exactly the verified symbols, with
  no startup section, and no undefined symbol has a verified prefix (references resolved within
  the unit are not restricted).
- The facet does not inspect symbol visibility. `-fvisibility=hidden` is a default, not an
  invariant: a `clang` unit can mark a definition `visibility("default")`, and the image check's
  `-rdynamic` refusal applies to `lvcc` units only.

### The `lvcc` level, object-built (milestone 1b)

The facet keeps every check of the `clang` level, clang included as a gate (`-fsyntax-only`, no
object), and the pinned `lean-cc` compiles the unit, on `lean-verified-c-compiler`'s `lvcc-compile`
interface (#298, `920b53e6a`, docs/LVCC-COMPILE.md there).

- **The pinned `lean-cc`, trusted on build.** `c/lean-cc-rev` names the commit, and
  `scripts/lean-cc-pin.sh` builds it from a fresh checkout of that commit, at that commit's own
  toolchain, into `c/.lake/lean-cc/<rev>/` with `pin.json`. The facet runs that file only (no path
  or variable selects another), after checking that it is not a symlink and that its SHA-256 is the
  one `pin.json` gives; every AST record must name that digest. Nothing ties the binary's bytes to
  the commit except that the installer built it: **the installer and the machine that ran it are a
  trusted provisioning boundary.** The facet detects a binary changed after installation, not a
  binary and `pin.json` replaced together. Only the fixture library `CLvccPin` reads another root
  (`c/.lake/lean-cc-fixture/<rev>/`).
- **`lean-verified-c-compiler`'s own trusted base** for `lean-cc -c` objects: the record writer and
  `--check-ast-record`, its frontend's elaboration, the assembly printer, and the host `gcc` and
  assembler it runs (their versions are recorded in `unit.json`). `lean-cc` runs in a cleared
  environment (`LC_ALL=C`, `PATH=/usr/bin:/bin`, a fresh `XDG_CACHE_HOME`). Docs/LVCC-COMPILE.md
  requires the proof's `VerifiedCCSpec` and the record's `lean-cc` to come from the same revision;
  nothing checks that yet, since no proof uses it.
- **`lean-cc` compiles clang's preprocessed snapshot**, the very text the gate checks and the scans
  read, passed as `./<name>`. So clang's preprocessor is the only one an `lvcc` unit has (checked
  against the frontend's by the token comparison above); `lean-cc`'s preprocessor only reads line
  markers. No host header reaches the unit: every file of the record's AST file table and its
  `intakeInputs.systemFiles` must be one the snapshot's line markers name.
- **The snapshot rule** (`lvccSnapshotProblem?`), trusted to cover every macro `lean-cc`'s
  preprocessor predefines and every builtin whose meaning differs:
  - no directive but line markers;
  - no identifier reserved to the implementation other than the C and GNU keyword spellings and
    `__func__`, nor `linux`, `unix` or `i386`, so no macro `lean-cc` predefines can expand in the
    text;
  - no builtin outside `lvccBuiltins` (the byte swaps, the bit counts, the generic overflow builtins
    and `__builtin_unreachable`: fixed arithmetic both compilers agree on at any optimisation level;
    not `__builtin_expect`, `__builtin_constant_p`, `__builtin_object_size`, `__builtin_trap` or
    `__builtin_memcpy`). **`lvccBuiltins` is trusted to list only builtins that clang, at the pinned
    flags, and the pinned `lean-cc` give the same meaning**; it was taken by reading `lean-cc`'s
    slices and the frontend's elaboration at the pin, and must be read again when the pin moves;
  - no declaration or definition of a reserved name and no label of one (`reservedDecls`, on the
    gate's AST dump; clang's implicit builtin declarations excepted), so an allowlisted builtin can
    only be called.
- **The record.** `lean-cc --check-ast-record` must accept it for the object; its producer digest
  must be the pinned file's, its object and unit digests the object's and the check's, its source
  the staged file and its profile `C.Profile.base`. Any diagnostic `lean-cc` prints fails the unit.
  The facet writes the proof identity (`identity.json`, `AstRecord.identity`).
- **The flags not expressed** (`lvccNotExpressed`, recorded in `unit.json`). Decision 14a accepts
  compiling an `lvcc` unit without these flags of the `clang` level, rather than refusing it; every
  other flag outside the facet's table is refused:
  - `-fstack-clash-protection`: a frame larger than the guard page is not probed. The main thread's
    stack has a large guard gap, but thread stacks have one guard page;
  - `-ffunction-sections`, `-fdata-sections`: placement only;
  - `-fPIC`: the unit is compiled `-fno-pie`, for executables only; a link that needs
    position-independent code fails in the linker;
  - `-fvisibility=hidden`: the verified symbols have default visibility (the export refusals below);
  - `-Werror`: replaced by failing on any diagnostic, and the clang gate keeps `-Werror`.

  Upstream `lean-cc` now supports stack-clash probing, the section flags and PIC, after the pinned
  commit, so moving the pin can express them. Only `-fvisibility=hidden` is pending, at
  kim-em/lean-verified-c-compiler#245.
- **The export refusals.** Because the verified symbols are not hidden, an `lvcc` unit must not be
  in a link that exports symbols. **The image check is the authoritative refusal** (`-rdynamic`, so
  `supportInterpreter`, with an `lvcc` unit). The Lake build's guards are best-effort: the fetch
  check of `verified_extern.o` (`lvccFetchProblem?`, an allowlist: a direct build, or Lake's own
  link of an executable without exported symbols, no exporting `moreLinkArgs`/`weakLinkArgs`
  (`exportingLinkArg?`) and no shared library in `moreLinkLibs`; a library's `:static`,
  `:static.export` and `:shared`, a module's `:dynlib` and any other fetch are refused), and the
  missing-facet diagnosis's refusal of `supportInterpreter`. A link outside Lake of the object is
  not checked unless the image check is run.
- **The "clang: no" caveat.** The table's "no" for clang at `lvcc` object-built holds only once the
  proof's unit is compared with the record's proof identity (docs/LVCC-COMPILE.md, assumption 2).
  That waits on the real statement: until then nothing ties a proof to the unit `lean-cc` compiled,
  and an `lvcc` unit trusts the stand-in exactly as a `clang` unit does, except that clang no longer
  compiles it (it still preprocesses and checks it).
- **What the identity comparison would not settle.** docs/LVCC-COMPILE.md at the pin lists the
  premises a consumer must meet for `compile_refines`, `compile_no_stuck` and `compile_safe`. These
  are whole-execution theorems about a linked image, and they exist today. The per-call result a
  binding needs, carrying a `C.CImplements` proof to the image (`CImplements.toImage`), does not
  (milestone 8). Even with the identity compared, these premises stay assumptions on this branch,
  which checks the object's record and audits the link inputs but establishes none of them in the
  model:
  - `LinkedFrom`: the objects and the foreign components link into the image the theorem is about.
    `lean-cc --check-image` would show it for a checked link, but it is not run on Lake's link;
  - the source units' link well-formedness (`C.Linked.WF`) and the foreign definitions' compatible
    C types;
  - the loader and the foreign components' fit (`Open.LinkLoaded`, `objsFit`, `declsFit`,
    `volsFit`), trusted;
  - footprint coverage (`Open.footprint` within `E.imageArea`);
  - intake of every other unit of the link (`compile_no_stuck`), and source safety (`compile_safe`).
- **Clang's gate.** `lean-cc` replaces clang's code generation only. Clang still parses the
  snapshot of EmitC's declarations and the unit (`-fsyntax-only`, `-Werror`), which is the check of
  each definition against its EmitC prototype, and writes the AST dump the reserved-declaration and
  label check reads. A proof-identity comparison would not replace those checks, so clang's parse
  and its ABI view of the prototypes stay trusted at `lvcc` object-built.
- **Source text and AST.** The theorems are about the AST, and an identity match says which AST and
  options they cover. That this AST is what the C text means still rests on the frontend's
  elaboration and freeze (docs/LVCC-COMPILE.md, *No claim about the C text*). So an AST-only claim
  drops the frontend's elaboration from its trusted base; a claim about the C source keeps it, at
  every level.

### The link audit and the replay (both compilers)

- **`lake run verified_extern_imagecheck EXE`** (the script in `c/lakefile.lean`, and
  `c/VerifiedExternCTools/ImageCheck.lean`). It builds what `EXE` links, so every facet runs in that
  invocation and checks its unit against the disk again. It refuses any consumer link argument, takes
  the digests of every artifact before the reader reads them, elaborates every linked module again
  (with Lake's deferred code generation where the module uses it) and requires the same `.olean`
  parts, IR and C file, so callers are recompiled from Lean's output for the very `.olean` the
  reader checks. It runs the reader and the unit tool (`--all`, the inventory) on those artifacts.
  The checker then requires:
  - each unit object to have the SHA-256 its facet recorded, and its record the inventory's symbols,
    identity hashes and compiler; for an `lvcc` unit, the AST record to have its recorded digest and
    the pinned `lean-cc` to accept it again, printing the recorded unit digest;
  - each caller object to be byte-identical to its recompilation, whose digest the request pins, to
    define no verified symbol and to refer only to the inventory's;
  - the link it makes itself from those objects and the toolchain's own link flags (derived from the
    sysroot the request names, whose `lean --githash` must be the checker's own and whose compiler
    must be `<sysroot>/bin/clang`), with `-z now` and `--no-gc-sections` last;
  - every input in the linker's trace to be a caller, a unit object, or an input of the toolchain's
    link profile (`toolchainInputs`, `clangInputs`), archive members included, each read in full and
    defining or referring to no verified symbol;
  - every inventory symbol defined once in the image, and no other verified symbol global.

  It publishes the image and `image.json` only after every check passes. Trusted: the script and the
  checker; `lld`'s trace (`--trace`) being complete; the ELF and archive readers; the allowlist of
  toolchain inputs, whose code is the Lean runtime's and the system's; `sha256sum`. The toolchain
  installation and the checker's faithful native execution are trusted: a matching githash checks
  the revision, it does not authenticate the installation or its binaries. **The provenance of the
  request and the facet outputs is trusted.** The checker compares each unit object's digest with
  its adjacent `unit.json`, and the records with the inventory, but does not establish that the
  facet produced that pair; and the standalone checker reads an existing `request.json` without
  rerunning the build or the reader. Matching digests establish consistency, not provenance: the
  request and the facet outputs must come from the trusted build and not be replaced during the
  audit. The linker map
  (`link.map`) is written for diagnosis only, and nothing reads it. A caller object built with `-g`
  elsewhere can fail the byte comparison; that fails closed. At the `clang` level nothing ties an
  object's bytes to the proof.

  `image.json` records `status: image-checked` and always `level: "clang"`, for every image,
  `lvcc` units included; each unit's compiler, and for `lvcc` its record, unit and `lean-cc`
  digests, are recorded per unit. It certifies the link audit, never milestone 8's proof-to-image
  check.
- **`lake run verified_extern_replay --image EXE`** (the script, and
  `c/VerifiedExternCTools/Replay.lean`). It checks the digests of the image, the inventory, the
  setup file and the recorded Lean artifacts in `image.json`, and not those of the native link
  inputs, unit and caller objects, AST records or `lean-cc` binaries, so a replay pass does not
  revalidate the link inputs. Then, one process
  per binding module of the inventory, imports the module from exactly the recorded artifacts, takes
  a base of the toolchain's modules only, replays everything else in the closure of each spec,
  declaration, prototype and unit constant (`Kernel.Environment.replay`), and checks the standard
  axioms, the spec's type hash, the decoded statement against the inventory's units and symbol, and
  each unit's identity hash, recomputed from the replayed literal. It requires the same `image.json`
  before and after, and writes `replay.json`: `status: replay-checked`, the image's path and digest,
  the image record's path and digest, and each module's replay record. It records no compiler or
  guarantee level. Trusted: the script and the driver, the kernel's replay, and the toolchain's
  modules in the base. **The image record's provenance is trusted too.** The replay takes the
  image, the inventory, the setup and the artifact digests from the `image.json` it is given, and
  checks consistency with that record; it neither authenticates who wrote it nor reruns the link
  audit. So replay evidence (`--record FILE` included) holds only if that record is the unchanged
  output of a trusted image-check run.

### The trusted base per level

| Trusted | `clang` | `lvcc`, object-built (milestone 1b) | `lvcc`, image-checked (milestone 8) |
|---|---|---|---|
| clang's code generation for the unit, at the pinned flags, on a program the proof shows free of undefined behaviour | yes | not used (`lean-cc` generates the unit's code); that its replacement is verified is conditional on the proof identity and the theorem's premises (above). Clang still compiles the Lean-generated callers | not used |
| clang's gate: its parse of the snapshot, the check against EmitC's prototypes, the AST dump the reserved-name check reads | yes | yes | not built |
| clang's dependency file and line markers (the read-set check, the source scan) | yes | yes | not built |
| the C semantics agreeing with clang's x86-64 target (sizes, alignment, implementation-defined behaviour) | yes, beyond the choices checked | for the unit's code, no (`compile_refines`, under the same conditions) | no (`toImage`) |
| the clang-compiled callers and the unit's object agreeing at the native ABI boundary (argument passing, results) | yes (one compiler) | yes: clang checks C type compatibility in its gate, and the object audit checks ELF symbols, not calling convention | planned (milestone 8), not yet settled |
| clang reading the program the frontend elaborated | the same tokens are checked; clang's parse of them is trusted | no (`lean-cc` elaborates the checked snapshot) | no (`toImage`) |
| the pinned frontend: its elaboration and freeze, the record replay, its headers, its internal preprocessor and the token comparison | yes | yes; for an AST-only claim, not once the proof identity is compared; for a claim about the C text, yes | for an AST-only claim, no (`toImage`); for a claim about the C text, yes |
| the theorem's remaining premises (`LinkedFrom`, link well-formedness, the loader and foreign fit, footprint coverage) | not applicable | yes, assumed | those `toImage` does not discharge, listed with the C backend |
| `clangBuiltins`, the refusals and the implementation-defined comparison of *The units* | yes | yes | not built |
| `lean.h`'s inline functions, as compiled into the unit | by clang | not reached in the tested configuration (`Glibc.LvccLeanHeader`: the snapshot rule refuses it) | no |
| the pinned `lean-cc` being the build of `c/lean-cc-rev` (the installer, trust on build) | not used | yes | not built |
| the snapshot rule, `lvccBuiltins`, and the flags not expressed (decision 14a) | not used | yes | not built |
| the export refusals (`-fvisibility=hidden` not expressed) | none: clang units get `-fvisibility=hidden` by default, which a unit can override, and nothing checks visibility | the image check (`lvcc` only); the Lake guards best-effort | not built (kim-em/lean-verified-c-compiler#245) |
| `lean-verified-c-compiler`'s trusted base | no compiler theorem used | yes | yes |
| the link and the loader | yes | yes | planned: what `toImage` and the startup proof establish about the linked verified units; `lld` and the loader per that trusted base |
| Lean's callers (valid objects, sound counts), the actual startup matching the source startup, and the runtime's progress and contracts | yes | yes | yes: assumptions of PLAN.md, *The trust story*, even at milestone 8 |
| the link audit: its script and checker, `lld`'s trace, the ELF and archive readers, the toolchain's inputs | yes, for an image-checked claim | yes, for an image-checked claim | yes |
| the replay: its script and driver, the kernel's replay, the toolchain's modules, and the image record's provenance | yes, for a replay-checked claim | yes, for a replay-checked claim | yes |
| the premises of `CImplements.toImage` that this repository cannot establish | not applicable | not applicable | yes, listed with the C backend |

The manifest records each symbol's compiler, and the reader can require a minimum level for a
target (`--min-level lvcc`), so a `clang` unit cannot pass for an `lvcc` one. That check reads only
the manifest's compiler selection: it does not distinguish `lvcc` object-built from image-checked.
Neither record does either: `image.json`'s `level` is always `clang`, and `replay.json` records
no level, so nothing on this branch can certify milestone 8.

## The audits

The gate for the ground rules is the semantic audit (`scripts/AxiomAudit.lean`): every declaration
of the built modules has only the standard axioms, no `implemented_by` other than Lean's own
`ctorIdx` of an inductive type, and only extern entries with the prefixes of the backends whose
readers run on the same modules. It trusts Lean's `collectAxioms` and the
`.olean` files it imports. `scripts/audit.sh` is a textual pre-check and is not relied on.
