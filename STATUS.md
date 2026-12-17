# Status of verified_extern

## Toolchain

`leanprover/lean4:v4.37.0` (`phase0/lean-toolchain`).

## Milestones complete

None.

## Milestone 0: lean-cc into asm_extern

The experiment has been run (`phase0/`). Its result is negative: `include_asm` rejects
`lean-cc`'s unedited output, so the exit criterion (built, image-checked) is not met. The proof
tools are not the gap.

- `phase0/Phase0/mix.c`: one scalar function, `vx_mix(a, b) = (a + b) ^ (b << 3)`.
- `phase0/Phase0/mix.s`: `lean-cc -O2 -S` at `lean-verified-c-compiler` `780d593`
  (`phase0/lean-cc-rev`), unedited. `regenerate.sh` reproduces it byte-identically. CI checks
  this. `lean-cc`'s unit record holds the source's canonical path, so the script compiles a copy
  at a fixed absolute path.
- `phase0/Phase0/Rejected.lean` pins the first rejection.
- `phase0/Phase0/mix.normalised.s` (`normalise.sh`) is the output with the rewrites below. It is
  admitted by the profile (stack budget 56), and `asm_exec` proves it against the prototype with
  no proof steps of its own (`phase0/Phase0/Mix.lean`, standard axioms). Nothing is bound to it.

What stands between `lean-cc`'s output and `asm_extern` d071f4c:

| `lean-cc` writes | `asm_extern` | Why `lean-cc` writes it |
|---|---|---|
| `.section .text,"ax",@progbits` | `include_asm` accepts only `.text`, `.rodata*`, `.note.GNU-stack` | spelling |
| an anchor label `__vcc_text.L…` before the entry label, with `.size …, 0` | the entry must be the first label | the unit's anchors, read by the image check |
| `.section .note.vcc.unit` with `.long`/`.byte`/`.balign` | rejected section | the unit record, read by `lean-cc`'s image check |
| `lea L(%rip), %r11; jmp *%r11` for every local jump, and `cmov` between two such labels before the jump for every conditional branch | `include_asm` does not parse `jmp *%reg`, and the profile has no indirect jumps | deliberate: no instruction's size depends on layout (`VerifiedCC/Backend/X64/Seq.lean`, *Sizes do not depend on the layout*) |
| stores through `lea d(%rsp), %rcx; movq %rax, (%rcx)` | the profile admits stack stores only as `d(%rsp)` | `lean-cc`'s addressing of spill slots |

`mix` has no conditional branch, so its rewrite only covers unconditional jumps. A function with
a branch also needs the `cmov`-selected target.

## Blocked

Everything after milestone 0 needs a producer milestone that has not landed (2026-12-17):

| Needs | State |
|---|---|
| `lean-ffi-proofs` milestone 1 (`LeanCImplements`, `LeanFnSpec`, `Own`) | planning only, no code |
| `lean-verified-c-compiler` milestone 14 (compile-a-frozen-AST API, standalone image check) | not started; milestones 4, 5 and 7 in progress |
| `lean-verified-c-compiler` milestone 6 (PIE) | in progress (the image check reads PIEs) |
| `lean-c-frontend` milestone 16 (`include_c`) | milestones 1–14 complete; 15 and 16 not |
