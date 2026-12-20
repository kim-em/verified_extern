# Status of verified_extern

## Toolchain

`leanprover/lean4:v4.38.0-rc1` for `core/` and `c/` (`core/lean-toolchain`, `c/lean-toolchain`:
lean-c-frontend's `inline_c` needs it); `leanprover/lean4:v4.37.0` for `phase0/`
(`phase0/lean-toolchain`). On rc1 the attribute leaves the axioms of imported proofs, which a module
cannot see, to the reader, which imports at the private level and refuses any it cannot resolve.

## Milestones complete

- Milestone 0 (#2, merged 2026-12-17): it builds, passes `asm_extern`'s image check and replay,
  and CI regenerates the assembly byte-identically.

## Done ahead of milestone 1

The backend-independent part of milestone 1's `core` (#3, merged 2026-12-17): the attribute,
the backend registry, IR-signature classification, the manifest, `#extern_info` and the reader,
exercised through a test backend, with must-fail fixtures for the attribute and the reader. The C
backend, the facet and the merged image check wait on the producers below. The compiler selector
(#10) and the scalar difftest (this PR: every scalar binding of the tests is called against its
compiled prototype on edge values, their combinations and random inputs, and a wrong one is caught)
are done. The difftest's object arguments, the RC check, and the checks that need a symbol's raw ABI
values (non-canonical NaN inputs, an assembly binding's canonical NaN result, a `Bool` result of
exactly `0` or `1`) wait on the C backend's call shims.
`docs/TRUST.md` (#4) is a first draft covering milestone 0 and the core.

## The C backend, on lean-c-frontend's `include_c` (draft, #12)

Milestone 1's `c` part at the `clang` level. The C units are lean-c-frontend's own (decision 13a):
a file unit is `include_c "f.c" using "c.json"`, an inline unit `inline_c … using "c.json"`, at
lean-c-frontend `85c8b066b` (#299, its main, with the minimal `<math.h>` of #296; the pin
lean-ffi-proofs takes too, so the two share a workspace). Every manifest is lean-ffi-proofs'
profile: `gnu17`, `NDEBUG`, `bit-field-type` rejected, no elementwise builtins, and
`"minimalMath": true` (the frontend's `<math.h>` defines `isnan` and `signbit` only, on bit tests,
and includes the C library's; the facet writes that header set, `headers --minimal-math`). The binding's statement is still the stand-in
`c/StandIn/LeanFFI.lean`, whose proofs are trivial (decision 9 a): it checks the plumbing, not a
guarantee. It has the real statement's final shape (lean-ffi-proofs decision 18 a),
`LeanCImplements [u] "vx_f" (LeanFnSpec.of ⟨[.uint64], .uint64⟩ f)`: the backend decodes the
literal signature and checks it against `f`'s type. The heads and argument positions are upstream's,
so the decoder needs no change at the swap; the swap itself also replaces the backend's import and
the `StandIn` library (and CI's audit of it) by lean-ffi-proofs' `c` package, the `From`
fixtures' stand-in memory type by lvcc's `VerifiedCC.C.Mem`, and the examples' `trivial` proofs by
real ones (under `LeanCImplementsFrom` where needed: upstream's FNV-1a and SipHash-1-3 use it, the
examples here use the plain head). The must-fail fixtures that no real proof can reach
(`Reject.Undefined` binds a symbol its unit does not define, which the real statement refuses)
keep a test-only copy of today's stand-in, under its own head and backend id, which only the
fixture libraries register and the facet and reader accept only where a library opts in
(planned, not built; `c/StandIn/LeanFFI.lean`). The backend also accepts
`LeanCImplementsFrom Inv units sym spec`
(registration `VerifiedExternC.cFrom`), the form lean-ffi-proofs' FNV-1a and SipHash-1-3 take
for bodies with locals or internal calls (lvcc #799); its guarantee is conditional on `Inv`
holding in every memory the call's environment operations can produce (`Accept.ImplFrom`,
`Accept.ImplFromConst`; the stand-in's `Inv` is over a
stand-in memory type, `LeanFFI.StandIn.Mem`, which becomes lvcc's `VerifiedCC.C.Mem` at the
swap).

- The backend, its reader and the `verified_extern.o` facet, which compiles each module's frozen C
  unit with the toolchain's clang at the pinned flags (`-O2 -fPIC -std=gnu17`, GNU C17, the extern
  C profile's dialect) and the flags its manifest gives (the search list in order; a manifest
  whose dialect is not `gnu17` is refused), and records the object's digest
  (`scripts/c-backend.sh`). It decodes the frozen `Included` value, checks the expected record
  against the disk (the manifest, found at the path the value records and not through a symlink,
  and the pinned `lean-cfront-embed`'s replay), has the pinned frontend elaborate the unit again
  and requires its freeze to be the constant's value exactly, writes the frontend's own headers
  with the pinned `lean-cfront-embed headers` and checks their digests, and compiles exactly the
  files the record pins: clang's dependency list of the unit alone must be the record's reads.
  Clang preprocesses with the frontend's macros (lean-c-frontend's own command line for a host
  clang: `-undef`, its predefined macros, the manifest's, its features header). Clang's predefined
  macros under the facet's flags (`clang -dM -E` on an empty unit, and the expansion of
  `__FLT_EVAL_METHOD__`, which `-dM` does not list) must be exactly the frontend's predefined-macro
  set for the manifest (`lean-cfront-embed predefines`, lean-c-frontend#279/#284, whose SHA-256
  each record keeps), beside the definitions of the frontend's features header. Its
  preprocessed tokens must be the frontend's own preprocessed text's, token for token, in one
  check of both texts that also refuses every pragma but the inert ones of the toolchain's and
  the frontend's headers (`once`, `diagnostic push`/`pop`/`ignored`, `clang deprecated`), any
  `_Pragma` left, universal character names and other non-ASCII characters outside literals, and
  every builtin but those clang and the frontend evaluate alike (`clangBuiltins`: `lvccBuiltins`
  and the ones `lean.h` calls, `__builtin_expect` only as `__builtin_expect(…, <literal>)`); a
  unit and its own headers may have no pragma at all, and no unit may declare a builtin's name or
  use it as a label (clang's AST). A manifest must reject `bit-field-type` (GCC's types of bit-fields),
  and no bit-field may have a type wider than `int` and a narrower width. EmitC's
  declarations are preprocessed apart from the unit, with no header: their fixed-width types are
  clang's own predefined type macros (`__UINT64_TYPE__`, …), so they declare no typedef that could
  clash with the unit's headers. Refused: two
  roots at one directory, a file read through an outer root, an include or `__has_include` name
  that is not a plain relative path, and a query clang answers itself (`__has_attribute`,
  `__COUNTER__`, …) in the unit or a header of a user root. A system root's headers (glibc's
  `sys/cdefs.h` asks `__has_attribute`, and spells `_Pragma` in macros) are left out of the
  raw-text scan for queries; the lexical scan keeps its character, trigraph and digraph
  refusals there (NUL, carriage returns, other control characters, and non-ASCII characters
  outside a comment, which clang may read as whitespace or a line end, quietly in a system header;
  `Reject.SysNonAscii`) and, of the directives, refuses only line directives, with lines spliced as clang splices them (a backslash, spaces and a newline
  included, in the query scan too); the rest is checked after expansion instead:
  what an answer or a pragma there changes reaches the unit's tokens, its reads, its pragmas or its
  predefined macros, which the token, record and macro checks compare (the argument is at
  `VerifiedExternC.Units.systemRoot`); their snapshot lines are still scanned for `asm`, aliasing
  and startup attributes, location builtins and directives. A warning of the frontend's
  preprocessing or elaboration fails the facet, as clang's do (`-Werror`), also in a system
  header, where clang keeps quiet (`Reject.SysWarning`, and `Reject.WideEnum` for an elaboration
  warning); `Reject.SysSplice` and `Reject.SysNul` hide a `#line` in a system root's header, and
  `Reject.SysQueryRead` answers a query otherwise there so that only the files read differ;
  `Reject.SysApostrophe` hides a `#line` after a header name with an apostrophe. Clang's line
  markers are checked against the include structure (`markerProblem?`): only a system header may
  have the flag `3` (`Reject.SysHeaderPragma`: a system header's macro that expands to
  `_Pragma("GCC system_header")` in a user header), a file is entered and left only by the flags
  `1` and `2`, matching the include stack, and every marker names a file clang read; so a
  directive the raw scan misses in a system header cannot give a user file's lines to a system
  header. No file is skipped: there are two levels, and the toolchain's and the frontend's headers
  are read at the system level like a system root's (raw text: non-ASCII characters in comments
  only, for `lean.h`; snapshot lines: the inert pragmas `--same-tokens` admits, `inertPragma`, one
  definition in both, checked by scripts/c-backend.sh), so a system header's lines that pass for a
  toolchain header's gain nothing (`Reject.SysImpersonate`: a GNU marker pair around an `__asm__`
  label, which the raw scan refuses, and the snapshot scan would). A manifest may have machine roots (lean-ffi-proofs' `usr`, bound by `M.local.json`
  or a roots file, never checked in; a relative directory in `M.local.json` is read from the
  build's working directory, by the record check, the elaboration and the units check alike):
  clang searches them in the manifest's order (`-isystem` for a system
  root), and every file read through one is pinned by SHA-256 in the record, like any other. A
  record then pins this host's headers, so a checkout on a machine whose headers differ fails the
  record check (it does not compile other bytes); such units are not portable. The C library's own
  headers, as lean-ffi-proofs' profile reaches them through `lean.h` (which then includes
  `<math.h>`), pass the facet: the units that include `lean.h` (`CGlibc`: lean-ffi-proofs' FNV-1a,
  `Glibc.Fnv1a`, and `Glibc.LeanHeader` must build, the `lvcc` `Glibc.LvccLeanHeader` must fail)
  run in scripts/c-backend.sh's disposable copy, with the C library bound there and their records
  written for that host's headers. The facet refuses a workspace whose `LeanCFrontend` is not at the pinned
  commit, or whose checkout's files (or those of the packages it requires, at the workspace
  manifest's commits) are not that commit's, read from the disk and compared with the commit's
  blob hashes, with no file flagged `assume-unchanged` or `skip-worktree`: one check per build
  (the target `frontend_checkout`), which the facets and `cRecords` share. The records are written by `lake exe
  lean-cfront-embed update` (and `update-inline`) only, and checked into the repository; a consumer
  library runs the pinned `check` first (`cRecords`, `extraDepTargets`).
  Must-fail: the record drifted (C edited after `update`), a missing or symlinked manifest, a
  `c17` manifest, a manifest that defines no `NDEBUG`, a forged value
  (the record and source of one file, the elaborated program of another), the queries above, a
  query through a manifest macro (caught by the token comparison), two roots at one directory,
  `LeanCFrontend` at another commit, its checkout patched, and patched with the file flagged
  `assume-unchanged`, and `hardwarefloat` changed; `#pragma STDC FENV_ACCESS ON`, `#pragma once` in a
  unit's own header, `__builtin_expect` with a side-effecting hint, a `clang` unit declaring
  `__builtin_popcount` or using it as a label, `_Pragma("STDC FP_CONTRACT OFF")`, a `clang`
  unit calling `__builtin_constant_p`, an identifier spelled `\u03b1`, a manifest that does not
  reject `bit-field-type`, a 40-bit `unsigned long` bit-field (and the frontend refuses `_Generic`
  of a bit-field), a manifest whose predefined-macro set is not clang's (it defines the frontend's
  own `__lean_cfront_elementwise_builtins`, which the features header removes for clang; the tokens
  agree), and one that undefines `__lean_cfront_has_extension_c_atomic`, which the features header
  defines again for clang; must-build: a unit asserting the implementation-defined choices (plain `char`,
  enumeration types, structure layout with `packed`, `_Alignas` and bit-fields, `long double`, a
  64-bit `unsigned long` bit-field in use), a `__builtin_expect` whose first argument has a comma
  in `?:`,
  which both compilers check, a unit branching on a
  macro of `lean.h`, one branching on clang's own predefined macros, an inline unit that includes
  the file at its own logical name, a header whose path starts with an inner root's directory
  name, a unit whose manifest has no `<stdint.h>`, macros of several parameters in a manifest (the
  set writes `(x, y)`, clang's `-dM` `(x,y)`), and a unit whose manifest has a machine root, in a
  library of its own, also built from a consumer workspace with a binding relative to it. In core, a binding whose spec is proved from an axiom
  in an imported module's private part builds, and the reader refuses it.
- The missing-facet diagnosis: a linked library or executable with C bindings whose native facets
  omit `verified_extern.o` fails before the link, with the lakefile lines to add.
- The link audit, `lake run verified_extern_imagecheck EXE`: the link in the checked profile
  (`-z now`, `--no-gc-sections` last); every consumed input (archive members included) is a caller
  object byte-identical to its recompilation, a unit object with the digest its facet recorded, or
  an allowlisted toolchain input with no verified symbol; it writes the checked image and
  `image.json`.
- The replay, `lake run verified_extern_replay --image EXE`: the digests of the image, its inventory
  and every artifact, then the kernel on each binding module's closure, in a fresh process.
- `scripts/c-image.sh`: the examples image-checked, replayed and run from their checked images, and
  the image-level must-fail fixtures (among them a changed unit object, a changed image, a missing
  facet, and a spec proved from a theorem the kernel never checked).

What remains for milestone 1 is to replace the statement stand-in by `lean-ffi-proofs`'
`LeanCImplements` and `lean-verified-c-compiler`'s `C.CImplements` (*Waiting on*): then the specs
are real proofs about the elaborated unit.

## Milestone 1b: the `lvcc` compiler, object-built (draft, on the statement stand-in)

On `lean-verified-c-compiler`'s `lvcc-compile` interface (kim-em/lean-verified-c-compiler#290 item
1, landed in #298 at `920b53e6a`, docs/LVCC-COMPILE.md there).

- The attribute and the validator accept `(compiler := lvcc)` (and the option
  `verified_extern.compiler`). For such a unit the `verified_extern.o` facet keeps every check of
  the `clang` level, and the pinned `lean-cc` compiles clang's preprocessed snapshot itself, the
  one text clang's gate checked (`-fvcc-ast-record=`): no header and no macro reaches `lean-cc`
  that clang did not see, and the record's files must be the snapshot's. The snapshot may keep
  only line markers, no reserved identifier outside the C and GNU keywords (so it cannot depend on
  a macro such as `__PIE__` that the two compilers would predefine differently), and no builtin
  but the fixed-arithmetic ones both compilers agree on (`lvccBuiltins`: the byte swaps, the bit
  counts, the generic overflow builtins and `__builtin_unreachable`; not `__builtin_constant_p`,
  which clang at `-O2` and lean-cc fold differently); the unit may name such a builtin only to
  call it, never declare or define it (clang would take the unit's declaration, lean-cc the
  builtin), nor declare any other reserved name or use one as a label, which the gate's AST dump
  shows. The staged snapshot is passed as `./<name>` (a name of more than 128 bytes is staged as
  its digest, since lean-cc's driver writes `0-<stem>.s` beside it).
  `lean-cc --check-ast-record` must accept the record for the object, whose producer digest must
  be the pinned file's. `unit.json` records the compiler, the pin, the record's digest, the
  post-intake unit's digest, the proof identity (`identity.json`, `AstRecord.identity`) and its
  digest, and the code-generation flags `lean-cc` cannot express. Any other flag outside the
  facet's table is refused, and so is any diagnostic `lean-cc` prints.
- The handoff (both compilers): the facet works in a private run directory (setup, unit list,
  snapshots, gate, compile, scans), and publishes the object with its record `unit.json` (and the
  AST record and identity) by renaming it to a directory named by the digest of that record, whose
  path Lake gets: a concurrent build cannot substitute a file, and a comment-only edit gets its
  own record. A publication is reused only if its object, record and identity still have the
  digests its name and record give. The staged snapshot and the facet's declarations sit at
  paths their bytes give (a directory named by a fixed-length digest of the name and bytes), so
  unchanged inputs give byte-identical objects, records, identities and traces (checked by
  building twice).
- The pin: `c/lean-cc-rev`, built by `scripts/lean-cc-pin.sh` (at that commit's own toolchain,
  ignoring `ELAN_TOOLCHAIN`) into `c/.lake/lean-cc/<rev>/` with `pin.json` (`rev`, `tree`,
  `sha256`, `toolchain`, `version`); the facet runs that file only, after checking its digest (no
  path or variable). The installer and its installation are a trusted provisioning boundary. The
  one exception is the fixture library `CLvccPin`, whose modules alone read the fixed scratch root
  `c/.lake/lean-cc-fixture/<rev>/`, so the wrong-pin fixtures never touch the live installation.
- The image check (link audit) takes mixed images: each unit's compiler must be the one its
  bindings' manifests select, and an `lvcc` unit's record must still have its digest and pass the
  pinned `lean-cc`'s check again. Its level stays `clang`: image-checked at `lvcc` is milestone 8.
- Dynamic exports: `lean-cc` cannot hide the verified symbols. The image check is the
  authoritative refusal (`supportInterpreter`, `-rdynamic` and the like); the facet's guards on
  each fetch of the unit object are best-effort. They admit only Lake's own link of an executable
  without exported symbols (`linkInfo` without export, and no `moreLinkArgs`/`weakLinkArgs` that
  export or may: `-rdynamic`, `-Wl,-E`, response files, `--config` files, and no shared
  library in `moreLinkLibs`, to which the linker exports what it refers to) and a direct build of
  the facet; they refuse a library's `:static` (an archive cannot record how it will be linked:
  `moreLinkObjs` can put it in an exporting link), `:static.export`, `:shared`, a module's
  `:dynlib` (`precompileModules`) and anything else (a custom target's fetch). So an `lvcc`
  unit lives in a library of its own (`ExamplesLvcc`, `CAcceptLvcc`), never in one whose archive
  is built.
- `--min-level lvcc` (the reader) accepts the `lvcc` bindings and refuses the `clang` ones.
- Examples: `Examples.Mix` (phase 0's function, a file unit with a quoted include) and
  `Examples.Rotl` (inline, with a `static` helper), in the library `ExamplesLvcc`, linked by
  Lake's own PIE link with four clang units into `c_examples_difftest` (six bindings, zero
  disagreements), which is image-checked, replayed and run from its checked image. In
  `CAcceptLvcc`, `Accept.LvccView` builds only if `lean-cc` compiles clang's view (no host
  `<stdio.h>`, clang's `__PIE__`); `Accept.LvccAt`, in the file `@lvcc_at.c`,
  calls allowed builtins; `Accept.LvccLong249` and `Accept.LvccLong250` are `lvcc` units in files
  with names of 249 and 250 bytes (the longest whose expected records, `<file>.json`, fit a name).
- Must-fail: a unit outside `lean-cc`'s slices (a thread-local object, refused with `lean-cc`'s
  error naming it), a unit that includes `lean.h` (`Glibc.LvccLeanHeader`, above), a unit naming a reserved identifier (`__PIE__`),
  a unit naming `linux` after undefining clang's GNU-mode macro,
  a unit calling `__builtin_constant_p`, a unit calling `__builtin_expect` (which clang and the
  frontend evaluate alike but lean-cc does not), a unit declaring `__builtin_popcount`, a unit with a
  label of that name, a unit with an
  unused local (the gate's `-Werror`), one unit with two compilers, an `lvcc` binding in a
  `supportInterpreter` executable, in an executable with its own `-rdynamic` or `--config=` file
  or with a shared library in `moreLinkLibs`, fetched by a custom target,
  in a library's `:shared`, `:static` and `:static.export` (both archives in one invocation, with
  the unit's own facet still built) and in a module's `:dynlib`, the text anchor edited (another
  tag, another offset, a second copy, a global one, another name at the function, another symbol
  type, another section), a wrong pin in a scratch copy of the installation (another digest,
  another commit), a publication with a damaged identity (not reused; these two, and the
  regression below, in a disposable copy of the checkout), an AST record changed
  after the facet, a tampered record with its digest updated, another unit's record for the
  object, another `lean-cc` (another claimed digest, and changed bytes under the recorded one), an
  `lvcc` unit relabelled `clang`, a changed unit digest alone, and `-rdynamic` with an `lvcc` unit
  at the image check. A regression: a comment-only edit of a clang unit gives the same object
  bytes under a new record and key, leaving the first publication intact.

Not covered: nothing compares the record's proof identity with the unit a proof is about until
the statement stand-in gives way to `C.CImplements`; and `lean-cc` has no
PIC yet, so an `lvcc` unit is for executables (compiled with `-fno-pie`, linked into Lake's PIE);
and a link outside Lake of an `lvcc` object can export its symbols with nothing to refuse it but
the image check, if it is run. The real fix is `lean-cc` supporting `-fvisibility=hidden`
(decision 14, to request upstream if approved).

## Milestone 0: lean-cc into asm_extern

Complete, under PLAN.md's milestone-0 text (the fixture is the normalised assembly). Under the
original text the result is negative: `include_asm` rejects `lean-cc`'s unedited output.

- `phase0/Phase0/mix.c`: one scalar function, `vx_mix(a, b) = (a + b) ^ (b << 3)`.
- `phase0/Phase0/mix.s`: `lean-cc -O2 -S` at `lean-verified-c-compiler` `780d593`
  (`phase0/lean-cc-rev`), unedited. `regenerate.sh` reproduces it byte-identically, which CI
  checks; `lean-cc`'s unit record and its label tag depend on the source's canonical path, so the
  script compiles a copy at a fixed absolute path.
- `phase0/Phase0/Rejected.lean` pins `include_asm`'s first rejection of `mix.s`.
- `phase0/Phase0/mix.normalised.s` is the fixture: the export step `normalise.sh` applied to
  `mix.s`, with the rewrites below; CI regenerates it too. It is admitted by the profile (stack
  budget 56), and `asm_exec` proves it against the prototype with no proof steps of its own
  (`phase0/Phase0/Mix.lean`, standard axioms). `Phase0.mix` is bound to it with `@[asm_extern]`;
  `phase0_demo` calls it, passes `asm_extern`'s image check and replay, and the checked image
  runs.

What stands between `lean-cc`'s output and `asm_extern` d071f4c:

| `lean-cc` writes | `asm_extern` | Why `lean-cc` writes it |
|---|---|---|
| `.section .text,"ax",@progbits` | `include_asm` accepts only `.text`, `.rodata*`, `.note.GNU-stack` | spelling |
| an anchor label `__vcc_text.L…` before the entry label, with `.size …, 0` | the entry must be the first label | the unit's anchors, read by the image check |
| `.section .note.vcc.unit` with `.long`/`.byte`/`.balign` | rejected section | the unit record, read by `lean-cc`'s image check |
| `lea L(%rip), %r11; jmp *%r11` for every local jump, and `cmov` between two such labels before the jump for every conditional branch | `include_asm` does not parse `jmp *%reg`, and the profile has no indirect jumps | deliberate: no instruction's size depends on layout (`VerifiedCC/Backend/X64/Seq.lean`, *Sizes do not depend on the layout*) |
| stores through `lea d(%rsp), %rcx; movq %rax, (%rcx)` | the profile admits stack stores only as `d(%rsp)` | `lean-cc`'s addressing of spill slots |

`normalise.sh` makes the first three rewrites and, for the last two, rewrites the exact
two-instruction sequences into their direct forms. `mix` has no conditional branch, so the
`cmov`-selected jump does not occur; a function with a branch would need a further rewrite.

## Waiting on

Milestone 1 and later need producer interfaces that are not published yet (2026-12-17). PLAN.md
lists them; each stays here until its interface is published. Since decision 6d (#8), milestones
1–7 are at the `clang` level and the image-level needs belong to milestone 8.

| Needs | For | State |
|---|---|---|
| `lean-ffi-proofs` milestone 1: `LeanCImplements`, `LeanFnSpec`, `LeanFnSpec.of` and its coverage proofs | milestone 1 | planning only; session started 2026-12-17 (kim-em/lean-ffi-proofs#2 for the two levels) |
| `lean-ffi-proofs` milestones 2–4 | milestones 2–4 | planning only |
| `lean-verified-c-compiler` milestone 14's C-level part: `C.CImplements`, `CallInTotal`, `c_exec` | milestone 1 | `C.CallInTotal` and `C.CImplements` published (#495, `946415805`, the #239 part), not yet used here; `VerifiedCCLogic` and `c_exec` (#241) not done; milestone 14's plan (#236) still open |
| `lean-verified-c-compiler` milestone 14's rest: the compile-a-frozen-AST API, the AST-only image check, `CImplements.toImage`, the checked link profile | milestone 8 (`lvcc`) | proposed, #236 |
| `lean-ffi-proofs`' `LeanCImplements.link` and `.transport`, and a checked `StartupOK` proof for the linked C unit list | milestone 8 | waits on `lean-ffi-proofs` 1 and compiler 14 |
| `lean-verified-c-compiler` milestone 6: PIE (Lake links PIE), then PIC | milestones 6, 8 | in progress (the image check reads PIEs) |
| `lean-verified-c-compiler` milestone 9: the PIE reader's support for foreign TLS (the Lean runtime's `PT_TLS` in Lake's default link) | milestone 8 | not started (#290 item 2) |
| `lean-verified-asm`: the Kraken changes `asm_extern` relies on, in the compiler's pin | milestone 5 | not requested yet |
| `lean-verified-c-compiler` milestone 6's PIC and milestone 14's shared objects | milestone 6 at the `lvcc` level (milestone 8) | not started |
| Two Lake changes: interception of the `Module.dynlib` and `LeanLib.shared` link jobs (the checking wrapper, with its inputs on a cache restore), and an importer-side hook that validates the complete ordered load scope before each load | milestone 6 | to be drafted for the human |
| `lean-ffi-proofs` milestone 5: the closure and thunk contracts, the relaxed-atomic RC change in a Lean release, the compiler's milestone-10 concurrency theorem | milestone 7 | planning only |
| The concurrent per-call corollary covering Lean's relaxed RC operations (a `[from verified_extern]` request) | milestone 7 at the `lvcc` level (milestone 8) | not requested yet |
| The per-invocation difftest harness, instrumenting RC operations inlined into the frozen units | milestone 7 | this repository, after milestone 4 |

Published, and pinned here, so no longer waited on:

| Needs | For | State |
|---|---|---|
| `lean-c-frontend` milestone 16: `include_c`, the expected header record, the typedef-name field | milestones 1, 2 | the typedef-name field (#193, via #225: `DeclLoc.spelling`), `include_c` and `inline_c` (#271, #272), the predefined-macro set (#279, #284) and the minimal `<math.h>` (#296, #299) published; package and namespace `LeanCFrontend` (#221); pinned at `85c8b066b` |
| `lean-verified-c-compiler`'s `lvcc-compile`: one unit compiled with an AST record, and its check | milestone 1b | published (#290 item 1, #298); pinned at `920b53e6a` (`c/lean-cc-rev`) |
