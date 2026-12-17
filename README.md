# verified_extern

`@[verified_extern spec]` binds a Lean declaration to a foreign implementation that is proved to
compute it (given enough native stack at each call, a premise stated to users; at the `lvcc`
level, an image-checked binding without a stack-bound certificate can still end in a witnessed
stack-exhaustion fault, with only a matching-prefix guarantee, which the certificate and the
headroom premise together rule out). A native `lake build` with the backend's facet wired in (`verified_extern.o` for C
externs, `asm_extern.o` for assembly ones, both in a mixed package) compiles exactly the proved
implementation. A build of Lean artifacts only does not run the native facet, and a static archive
(which a wired `lake build Lib:static` does build with the facet) does not establish final symbol
resolution, so neither is evidence that the image is what was proved; a separate image-check
command relinks, checks the linked image and writes the copy to ship. There are two backends: C proved with
[lean-ffi-proofs](https://github.com/kim-em/lean-ffi-proofs)' `LeanCImplementsAll` (the
area-quantified form of its `LeanCImplements`), or from milestone 7 its concurrent counterpart (a `LeanCImplementsAll`
binding stays sequential-only), and compiled by clang by default (the `clang` level, which
trusts clang and the frontend's printer, and where the image check is the link audit, the
caller checks and the source-level certificate gates) or by `lean-cc` (the `lvcc` level, whose image check carries the proof to the
linked bytes), and x86-64 assembly proved with [asm_extern](https://github.com/kim-em/asm_extern).
At both levels, a sequential entry in a concurrent image that has only safety evidence is
marked safety-only and has no functional guarantee in that image; ordinary Lean calls to it are
refused unless they carry caller-safety evidence (the safety-only rule of
[lean-ffi-proofs#9](https://github.com/kim-em/lean-ffi-proofs/pull/9), which owns it).

The guarantee of a shipped image holds under the trust conditions of PLAN.md, *The trust story*
(for example, that the running process resolves each external reference the audit checked, a
clang-introduced `memset` call or an ordinary one, to the audited provider or one meeting the same
contract). Bindings with closure arguments are conditional too: their guarantee holds under stated
premises on the closure.

**Status: planning.** There is no code yet. See [PLAN.md](PLAN.md).

Sibling repositories:
- [lean-ffi-proofs](https://github.com/kim-em/lean-ffi-proofs): Lean's object model, the RC
  discipline, the runtime contracts and the proof tools.
- [lean-verified-c-compiler](https://github.com/kim-em/lean-verified-c-compiler): `lean-cc`, a
  verified C compiler.
- [lean-c-frontend](https://github.com/kim-em/lean-c-frontend): C preprocessing, parsing and
  elaboration, and `include_c`.
- [asm_extern](https://github.com/kim-em/asm_extern): verified assembly behind `@[extern]`,
  which registers as a backend here.

Licensed under the Apache License 2.0; see [LICENSE](LICENSE) and [NOTICE](NOTICE).
