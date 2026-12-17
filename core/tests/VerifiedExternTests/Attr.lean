/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.TestBackend

/-! # The attribute's shared checks, through the test backend: accepted declarations. -/

open Lean VerifiedExtern VerifiedExternTests

namespace VerifiedExternTests.Accept

def add.prototype (a b : UInt64) : UInt64 := a + b
theorem add.spec : TestImpl "vx_add" "scalar,scalar" "scalar" add.prototype := trivial
@[verified_extern add.spec] def add := add.prototype

/--
info: VerifiedExternTests.Accept.add
  symbol: vx_add
  backend: VerifiedExternTests.test
  signature: (UInt64, owned) × (UInt64, owned) → UInt64
  ownership: [scalar, scalar] → scalar
  C prototype: uint64_t vx_add(uint64_t, uint64_t);
  spec: VerifiedExternTests.Accept.add.spec
  prototype: VerifiedExternTests.Accept.add.prototype
  module: VerifiedExternTests.Attr
  compiler: clang
  test: "yes"
-/
#guard_msgs in #extern_info add

-- The declaration is now an extern with the symbol, and the kernel still sees the prototype.
run_meta do
  unless getExternNameFor (← getEnv) `c ``add == some "vx_add" do throwError "not an extern"
example : add = add.prototype := rfl

/-- A borrowed object, an owned object, an erased proof, `Bool` and `Float32`. -/
def mixed.prototype (a : UInt64) (b : @& ByteArray) (c : Array Nat) (_h : a = a) (d : Bool)
    (e : Float32) : UInt8 :=
  if d && e == 0 then (a.toUInt8 + b.size.toUInt8 + c.size.toUInt8) else 0
theorem mixed.spec :
    TestImpl "vx_mixed" "scalar,borrowed,owned,erased,scalar,scalar" "scalar" mixed.prototype :=
  trivial
@[verified_extern mixed.spec] def mixed := mixed.prototype

/--
info: VerifiedExternTests.Accept.mixed
  symbol: vx_mixed
  backend: VerifiedExternTests.test
  signature: (UInt64, owned) × (obj, borrowed) × (obj, owned) × (lcErased, owned) × (UInt8, owned) × (Float32, owned) → UInt8
  ownership: [scalar, borrowed, owned, erased, scalar, scalar] → scalar
  C prototype: uint8_t vx_mixed(uint64_t, lean_object*, lean_object*, uint8_t, float);
  spec: VerifiedExternTests.Accept.mixed.spec
  prototype: VerifiedExternTests.Accept.mixed.prototype
  module: VerifiedExternTests.Attr
  compiler: clang
  test: "yes"
-/
#guard_msgs in #extern_info mixed

/-- An object result; `Nat` is `tobj`. -/
def push.prototype (a : Array UInt64) (n : Nat) : Array UInt64 := a.push n.toUInt64
theorem push.spec : TestImpl "vx_push" "owned,owned" "owned" push.prototype := trivial
@[verified_extern push.spec] def push := push.prototype

/--
info: VerifiedExternTests.Accept.push
  symbol: vx_push
  backend: VerifiedExternTests.test
  signature: (obj, owned) × (tobj, owned) → obj
  ownership: [owned, owned] → owned
  C prototype: lean_object* vx_push(lean_object*, lean_object*);
  spec: VerifiedExternTests.Accept.push.spec
  prototype: VerifiedExternTests.Accept.push.prototype
  module: VerifiedExternTests.Attr
  compiler: clang
  test: "yes"
-/
#guard_msgs in #extern_info push

/-- Eta-expanded definitions are accepted; a backend may state no ownership list. -/
def sub.prototype (a b : UInt32) : UInt32 := a - b
theorem sub.spec : TestImpl "vx_sub" "-" "-" sub.prototype := trivial
@[verified_extern sub.spec] def sub (a b : UInt32) := sub.prototype a b

run_meta do
  unless getExternNameFor (← getEnv) `c ``sub == some "vx_sub" do throwError "not an extern"

end VerifiedExternTests.Accept

namespace VerifiedExternTests.Accept

/-- The platform premise is stripped before dispatch, for a signature with `USize`. -/
def width.prototype (a : USize) (b : ISize) : USize := a + b.toUSize
theorem width.spec : System.Platform.numBits = 64 →
    TestImpl "vx_width" "scalar,scalar" "scalar" width.prototype := fun _ => trivial
@[verified_extern width.spec] def width := width.prototype

run_meta do
  unless getExternNameFor (← getEnv) `c ``width == some "vx_width" do throwError "not an extern"

end VerifiedExternTests.Accept

namespace VerifiedExternTests.Accept

/-- The platform premise is recognised up to definitional equality, by the attribute and the
reader alike. -/
abbrev Is64 : Prop := System.Platform.numBits = 64
def width2.prototype (a : USize) : USize := a * 2
theorem width2.spec : Is64 → TestImpl "vx_width2" "scalar" "scalar" width2.prototype :=
  fun _ => trivial
@[verified_extern width2.spec] def width2 := width2.prototype

-- A result class given by an `abbrev`: the backend and the reader's validator decode it alike.
abbrev scalarClass : String := "scalar"
def abbr.prototype (a : UInt64) : UInt64 := a * 5
theorem abbr.spec : TestImpl "vx_abbr" "scalar" scalarClass abbr.prototype := trivial
@[verified_extern abbr.spec] def abbr := abbr.prototype

-- The compiler: a declaration's choice, and the package default (the option).
def lv.prototype (a : UInt64) : UInt64 := a * 7
theorem lv.spec : TestImpl "vx_lv" "scalar" "scalar" lv.prototype := trivial
@[verified_extern (compiler := lvcc) lv.spec] def lv := lv.prototype

/--
info: VerifiedExternTests.Accept.lv
  symbol: vx_lv
  backend: VerifiedExternTests.test
  signature: (UInt64, owned) → UInt64
  ownership: [scalar] → scalar
  C prototype: uint64_t vx_lv(uint64_t);
  spec: VerifiedExternTests.Accept.lv.spec
  prototype: VerifiedExternTests.Accept.lv.prototype
  module: VerifiedExternTests.Attr
  compiler: lvcc
  test: "yes"
-/
#guard_msgs in #extern_info lv

def lvo.prototype (a : UInt64) : UInt64 := a * 9
theorem lvo.spec : TestImpl "vx_lvo" "scalar" "scalar" lvo.prototype := trivial
set_option verified_extern.compiler "lvcc" in
@[verified_extern lvo.spec] def lvo := lvo.prototype

-- The package default does not reach a backend with no choice of compiler.
def fx.prototype (a : UInt64) : UInt64 := a * 11
theorem fx.spec : TestFixed "vx_fx" fx.prototype := trivial
set_option verified_extern.compiler "lvcc" in
@[verified_extern fx.spec] def fx := fx.prototype

-- A selector written by a macro is a label: its macro scopes are not part of it.
macro "lvcc_binding" : command =>
  `(def mp (a : UInt64) : UInt64 := a * 13
    theorem ms : TestImpl "vx_macro_lvcc" "scalar" "scalar" mp := trivial
    @[verified_extern (compiler := lvcc) ms] def md := mp)
lvcc_binding

/-- info: some `lvcc -/
#guard_msgs in #eval do
  let some t := (manifestExt.getState (← Lean.getEnv)).find? ``lvo | return none
  return (Manifest.parse t).toOption.bind (·.compiler)

end VerifiedExternTests.Accept

namespace VerifiedExternTests.Accept

/-- A binding emitted by a command macro, whose names carry macro scopes: the manifest records
them losslessly, and the reader decodes them (`scripts/reader-fixtures.sh`). -/
macro "hygienic_binding" : command =>
  `(def hp (a : UInt64) : UInt64 := a + 3
    theorem hs : TestImpl "vx_hygienic" "scalar" "scalar" hp := trivial
    @[verified_extern hs] def hd := hp)
hygienic_binding

end VerifiedExternTests.Accept
