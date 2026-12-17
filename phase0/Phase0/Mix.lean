/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import AsmExtern

/-!
# Milestone 0: `lean-cc -S` output and `asm_extern`

`mix.c` is one scalar C function, `vx_mix(a, b) = (a + b) ^ (b << 3)`. `mix.s` is `lean-cc -O2 -S`'s
output for it, unedited (`regenerate.sh`; CI checks that it regenerates byte-identically).

At `asm_extern` d071f4c, `include_asm` rejects `mix.s` (`Rejected.lean` pins the first
rejection). `mix.normalised.s` is the fixture: `mix.s` through the documented, deterministic export
step `normalise.sh`, with the four rewrites listed in `STATUS.md`. It passes the profile,
`asm_exec` proves it with no proof steps of its own, and `Phase0.mix` is bound to it. The proof
and the image check cover the normalised assembly, not the unedited `lean-cc -S` output.
-/

open Kraken.X64 AsmExtern

public section

namespace Phase0

/-- What `vx_mix` computes. -/
def mix.prototype (a b : UInt64) : UInt64 := (a + b) ^^^ (b <<< 3)

/-- `lean-cc`'s output through the export step `normalise.sh`. -/
def mixNormalised : Program := include_asm "mix.normalised.s"

/-- `lean-cc` reserves 56 bytes of stack (six spill slots and the four callee-saved registers it
saves) and probes the reservation with `cmpb $0, (%rsp)`. -/
theorem mixNormalised_admits : Profile.admits mixNormalised "vx_mix" 56 = true := by
  decide +kernel

-- `kstep` logs every step it takes; the log is dropped.
#guard_msgs (drop info) in
/-- The normalised program, entered at `vx_mix`, computes `mix.prototype`. -/
theorem mix.spec : Implements mixNormalised "vx_mix" mix.prototype (stack := 56) := by
  asm_exec

/-- `vx_mix`, running the normalised `lean-cc` output. The kernel sees `mix = mix.prototype`. -/
@[asm_extern mix.spec] def mix := mix.prototype

end Phase0
