/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.TestBackend

/-! Bindings of the remaining scalar types, for the difftest's samplers and comparators
(`scripts/difftest.sh`); `tests/difftest/impls.c` implements them. Their statements are the test
backend's `True`. -/

open VerifiedExternTests

namespace DifftestFixtures.Scalars
def fmul2.prototype (x : Float) : Float := x * 2
theorem fmul2.spec : TestImpl "vx_fmul2" "scalar" "scalar" fmul2.prototype := trivial
@[verified_extern fmul2.spec] def fmul2 := fmul2.prototype

def f32add.prototype (a b : Float32) : Float32 := a + b
theorem f32add.spec : TestImpl "vx_f32add" "scalar,scalar" "scalar" f32add.prototype := trivial
@[verified_extern f32add.spec] def f32add := f32add.prototype

def ineg.prototype (a : Int32) : Int32 := -a
theorem ineg.spec : TestImpl "vx_ineg" "scalar" "scalar" ineg.prototype := trivial
@[verified_extern ineg.spec] def ineg := ineg.prototype

def bxor.prototype (a b : Bool) : Bool := a ^^ b
theorem bxor.spec : TestImpl "vx_bxor" "scalar,scalar" "scalar" bxor.prototype := trivial
@[verified_extern bxor.spec] def bxor := bxor.prototype

def cnext.prototype (c : Char) (k : UInt8) : UInt32 := c.val + k.toUInt32
theorem cnext.spec : TestImpl "vx_cnext" "scalar,scalar" "scalar" cnext.prototype := trivial
@[verified_extern cnext.spec] def cnext := cnext.prototype

def i64sub.prototype (a b : Int64) (c : ISize) : Int64 := a - b + c.toInt64
theorem i64sub.spec : TestImpl "vx_i64sub" "scalar,scalar,scalar" "scalar" i64sub.prototype :=
  trivial
@[verified_extern i64sub.spec] def i64sub := i64sub.prototype
-- An implicit scalar argument, which the generated call must still pass.
def implicit.prototype {k : UInt64} (a : UInt64) : UInt64 := a ^^^ k
theorem implicit.spec : TestImpl "vx_implicit" "scalar,scalar" "scalar" (@implicit.prototype) :=
  trivial
@[verified_extern implicit.spec] def implicit := @implicit.prototype

-- A scalar type spelled as an `abbrev`.
abbrev Word := UInt64
def alias.prototype (a : Word) : Word := a >>> 3
theorem alias.spec : TestImpl "vx_alias" "scalar" "scalar" alias.prototype := trivial
@[verified_extern alias.spec] def alias := alias.prototype
-- A scalar type spelled as an ordinary definition.
def Half := UInt32
def halve.prototype (a : Half) : Half := UInt32.div a 2
theorem halve.spec : TestImpl "vx_halve" "scalar" "scalar" halve.prototype := trivial
@[verified_extern halve.spec] def halve := halve.prototype
-- A scalar type spelled as an irreducible definition.
@[irreducible] def Sealed := UInt64
def keep.prototype (a : Sealed) : Sealed := a
theorem keep.spec : TestImpl "vx_keep" "scalar" "scalar" keep.prototype := trivial
@[verified_extern keep.spec] def keep := keep.prototype
-- A function type spelled as an irreducible definition.
def WordOp := UInt64 → UInt64
def twice.prototype : WordOp := fun a => a * 2
attribute [irreducible] WordOp
theorem twice.spec : TestImpl "vx_twice" "scalar" "scalar" twice.prototype := trivial
@[verified_extern twice.spec] def twice := twice.prototype
end DifftestFixtures.Scalars
