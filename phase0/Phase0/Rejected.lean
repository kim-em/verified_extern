/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import AsmExtern

/-!
# `include_asm` on `lean-cc`'s unedited output

The first rejection at `asm_extern` d071f4c. When `asm_extern` accepts `lean-cc`'s output this
test fails, and milestone 0 can bind `mix.s` itself (STATUS.md, *Milestone 0*).
-/

open Kraken.X64 AsmExtern

/--
error: include_asm: `.section .text,"ax",@progbits` at mix.s:3: the only sections supported are read-only data (`.rodata` or `.rodata.*`) and `.note.GNU-stack`
-/
#guard_msgs in
def mixRaw : Program := include_asm "mix.s"
