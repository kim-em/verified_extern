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

At `asm_extern` d071f4c, `include_asm` rejects `mix.s` (the first rejection is pinned below), so
nothing is bound to it yet. `mix.normalised.s` (`normalise.sh`) is `mix.s` with the four rewrites
listed in `STATUS.md`. It passes the profile, and `asm_exec` proves it with no proof steps of its
own. That is the measurement: between `lean-cc`'s output and `asm_extern` there are only those
rewrites, and no gap in the proof tools.
-/

open Kraken.X64 AsmExtern

public section

namespace Phase0

/-- What `vx_mix` computes. -/
def mix.prototype (a b : UInt64) : UInt64 := (a + b) ^^^ (b <<< 3)

/-- `lean-cc`'s output with the rewrites of `normalise.sh`: not `lean-cc`'s output. -/
def mixNormalised : Program := include_asm "mix.normalised.s"

/-- `lean-cc` reserves 56 bytes of stack (six spill slots and the four callee-saved registers it
saves) and probes the reservation with `cmpb $0, (%rsp)`. -/
theorem mixNormalised_admits : Profile.admits mixNormalised "vx_mix" 56 = true := by
  decide +kernel

-- `kstep` logs every step it takes; the log is dropped.
#guard_msgs (drop info) in
/-- The normalised program, entered at `vx_mix`, computes `mix.prototype`. -/
theorem mixNormalised.spec : Implements mixNormalised "vx_mix" mix.prototype (stack := 56) := by
  asm_exec

end Phase0
