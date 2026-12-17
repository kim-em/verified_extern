# Status of verified_extern

## Toolchain

`leanprover/lean4:v4.37.0` (`phase0/lean-toolchain`).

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
| The compiler's checked retirement of freed block announcements between calls: the source FOLLOWUP-7 step, and its refinement through the IRs and target | milestone 2 (source step), milestone 8 (refinement) | proposed, kim-em/lean-verified-c-compiler#236 |
| `lean-verified-c-compiler` milestone 14's first exit: `C.CImplements`, `CallInTotal`, `c_exec`, in the invariant-aware and trace-aware forms (kim-em/lean-verified-c-compiler#239, #241, #261) | milestone 1 | proposed, kim-em/lean-verified-c-compiler#236 |
| `lean-verified-c-compiler` milestone 14's later exits: the compile-a-frozen-AST API, the AST-only image check, `CImplements.toImage`, the checked link profile | milestone 8 | proposed, kim-em/lean-verified-c-compiler#236 |
| A checked `StartupOK` proof for the exact linked C unit list (PLAN.md, *The trust story*; source-level, also for the `clang` audit) | milestones 1, 8 | waits on `lean-ffi-proofs` 1 and compiler 14 |
| `lean-ffi-proofs`' `LeanCImplements.link` and `.transport` (published in its scalar exit, kim-em/lean-ffi-proofs#9) | milestones 1 (the `clang` audit's composition of separately certified units), 8 | waits on `lean-ffi-proofs` 1 and compiler 14 |
| `lean-verified-c-compiler` milestone 6: PIE (Lake links PIE), then PIC | milestones 6, 8 | in progress (the image check reads PIEs) |
| `lean-verified-c-compiler` milestone 9: the PIE reader's support for foreign TLS (the Lean runtime's `PT_TLS` in Lake's default link) | milestone 8 | not started |
| `lean-c-frontend` milestone 16: `include_c`, the expected header record, the typedef-name field | milestones 1, 2 | in part on frontend `main` (#225: `include_c "f.c" using "M.json"`, pinned environments, typedef names); provenance with header hashes (#194) and the #200 follow-up still to come |
| `lean-c-frontend` milestone 16, the #200 follow-up: the persisted sidecar locator, the public resolver and revalidation, the checked AST-to-C operation, the role-tagged occurrence list | milestone 1 | proposed, kim-em/lean-c-frontend#200 |
| `lean-verified-c-compiler` milestone 14's first exit: occurrence-aware slice intake | milestone 1 | proposed, kim-em/lean-verified-c-compiler#236 |
| The shared toolchain v4.38.0-rc1 (frontend `main` is on it): the compiler's move, kim-em/lean-verified-c-compiler#253 | milestone 1 | merged |
| The lvcc CFrontend repin PR (to be opened): the compiler's pin moved to published frontend `main` with the `LeanCFrontend` rename (#253 kept it at `82abe900`), then a later repin to the frontend commit that completes milestone 16 | milestone 1 | queued (the repin's scope is kim-em/lean-verified-c-compiler#236's) |
| `asm_extern`'s move to v4.38.0-rc1, kim-em/asm_extern#121 | milestone 5 | open PR |
| `lean-verified-asm`: the Kraken changes `asm_extern` relies on, in the compiler's pin | milestone 5 | not requested yet |
| `asm_extern`'s `FloatBridge` ported to the frontend-compatible `hardwarefloat`, with its replay pin aligned (#121 keeps the older `hardwarefloat`) | milestone 5 | not requested yet |
| `lean-verified-c-compiler` milestone 6's PIC and milestone 14's shared objects | milestone 8 (`lvcc` shared libraries) | not started |
| `lean-verified-c-compiler` milestone 14's visibility interop and checking link wrapper (with its clang-audit mode) | milestone 6 (`clang` exit) | proposed, kim-em/lean-verified-c-compiler#236 |
| Two Lake changes: interception of the `Module.dynlib` and `LeanLib.shared` link jobs (the checking wrapper, with its inputs on a cache restore), and an importer-side hook that validates the complete ordered load scope before each load | milestone 6 | to be drafted for the human |
| `lean-ffi-proofs` milestone 5's source-level exit: the closure and thunk contracts, the relaxed-atomic RC change in a Lean release, the compiler's milestone-10 concurrency theorem | milestone 7 | planning only |
| `lean-ffi-proofs` milestone 5's image-level exit | milestone 8 (threaded `lvcc` examples) | planning only |
| The concurrent per-call corollary covering Lean's relaxed RC operations (a `[from verified_extern]` request) | milestone 8 (threaded `lvcc` examples) | not requested yet |
| The compiler's intake exception for the bundled `<stddef.h>`'s `max_align_t`, if the pinned header root supplies `<stddef.h>` | milestone 8 | listed in kim-em/lean-verified-c-compiler#236 for its fixtures |
| The per-invocation difftest harness, instrumenting RC operations inlined into the frozen units | milestone 7 | this repository, after milestone 4 |
