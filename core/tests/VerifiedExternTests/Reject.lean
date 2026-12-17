/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTests.TestBackend
import VerifiedExternTests.Attr
import VerifiedExternTests.UnrecordedBackend

/-!
# The attribute's shared checks, through the test backend: rejected declarations

Each check that must fail has a fixture here. This file is the audit's one exception
(`scripts/audit.sh`): it contains `sorry`, an `axiom` and compiler overrides on purpose.
-/

open Lean VerifiedExtern VerifiedExternTests

namespace VerifiedExternTests.Reject

def f.prototype (a : UInt64) : UInt64 := a + 1

-- A spec proved with `sorry`.
/-- error: declaration uses `sorry` -/
#guard_msgs in
theorem sorried.spec : TestImpl "vx_sorried" "scalar" "scalar" f.prototype := by sorry
/--
error: verified_extern: `VerifiedExternTests.Reject.sorried.spec` depends on [sorryAx]; only `propext`, `Classical.choice` and `Quot.sound` are allowed
-/
#guard_msgs in
@[verified_extern sorried.spec] def sorried := f.prototype

-- A spec that uses a non-standard axiom.
axiom myAxiom : 1 = 2
theorem axiomatic.spec : TestImpl "vx_axiomatic" "scalar" "scalar" f.prototype := by
  have := myAxiom; trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.axiomatic.spec` depends on [VerifiedExternTests.Reject.myAxiom]; only `propext`, `Classical.choice` and `Quot.sound` are allowed
-/
#guard_msgs in
@[verified_extern axiomatic.spec] def axiomatic := f.prototype

-- A spec that is an axiom.
axiom isAxiom.spec : TestImpl "vx_isAxiom" "scalar" "scalar" f.prototype
/-- error: verified_extern: `VerifiedExternTests.Reject.isAxiom.spec` is an axiom -/
#guard_msgs in
@[verified_extern isAxiom.spec] def isAxiom := f.prototype

-- A spec that is not a theorem.
def notThm.spec : Nat := 0
/--
error: verified_extern: `VerifiedExternTests.Reject.notThm.spec` must be a theorem, but its type is not a `Prop`
-/
#guard_msgs in
@[verified_extern notThm.spec] def notThm := f.prototype

-- An unknown compiler.
theorem badCompiler.spec : TestImpl "vx_badCompiler" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: the test backend cannot build with the compiler `gcc` (it offers [clang, lvcc])
-/
#guard_msgs in
@[verified_extern (compiler := gcc) badCompiler.spec] def badCompiler := f.prototype

-- A compiler asked of a backend with no choice.
theorem fixedAsked.spec : TestFixed "vx_fixedAsked" f.prototype := trivial
/--
error: verified_extern: the fixed backend cannot build with the compiler `lvcc` (it offers [])
-/
#guard_msgs in
@[verified_extern (compiler := lvcc) fixedAsked.spec] def fixedAsked := f.prototype

-- A statement with no registered backend.
theorem noBackend.spec : True := trivial
/--
error: verified_extern: no backend is registered for `True`, the head of the statement of `VerifiedExternTests.Reject.noBackend.spec`; the registered heads are [VerifiedExternTests.TestImpl,
 VerifiedExternTests.TestFixed]
-/
#guard_msgs in
@[verified_extern noBackend.spec] def noBackend := f.prototype

-- A backend whose callback is registered in this process, but whose module's artifact does not
-- record the registration.
theorem unrecorded.spec : UnrecordedImpl f.prototype := trivial
/--
error: verified_extern: no backend is registered for `VerifiedExternTests.UnrecordedImpl`, the head of the statement of `VerifiedExternTests.Reject.unrecorded.spec`; the registered heads are [VerifiedExternTests.TestImpl,
 VerifiedExternTests.TestFixed]
-/
#guard_msgs in
@[verified_extern unrecorded.spec] def unrecorded := f.prototype

-- A recorded registration, but a callback with another token (from another build of the module).
theorem stale.spec : StaleImpl f.prototype := trivial
/--
error: verified_extern: no backend is registered for `VerifiedExternTests.StaleImpl`, the head of the statement of `VerifiedExternTests.Reject.stale.spec`; the registered heads are [VerifiedExternTests.TestImpl,
 VerifiedExternTests.TestFixed]
-/
#guard_msgs in
@[verified_extern stale.spec] def stale := f.prototype

-- A definition that is not a constant.
theorem notConst.spec : TestImpl "vx_notConst" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.notConst` must be defined as its prototype, `def VerifiedExternTests.Reject.notConst := P` for a constant `P`, but its value is
  fun a => a + 1
-/
#guard_msgs in
@[verified_extern notConst.spec] def notConst (a : UInt64) : UInt64 := a + 1

-- The statement is about another function (checked by the backend).
def g.prototype (a : UInt64) : UInt64 := a + 2
theorem other.spec : TestImpl "vx_other" "scalar" "scalar" g.prototype := trivial
/--
error: test backend: the statement is not about `VerifiedExternTests.Reject.other`
-/
#guard_msgs in
@[verified_extern other.spec] def other := f.prototype

-- A prototype with a compiler override.
def fast (a : UInt64) : UInt64 := a + 1
@[implemented_by fast] def overridden.prototype (a : UInt64) : UInt64 := a + 1
theorem overridden.spec :
    TestImpl "vx_overridden" "scalar" "scalar" overridden.prototype := trivial
/--
error: verified_extern: the prototype `VerifiedExternTests.Reject.overridden.prototype` has a compiler override (`@[implemented_by VerifiedExternTests.Reject.fast]`)
-/
#guard_msgs in
@[verified_extern overridden.spec] def overridden := overridden.prototype

-- A prototype that is itself an extern.
@[extern "some_c_function"] opaque externProto.prototype (a : UInt64) : UInt64
theorem externProto.spec :
    TestImpl "vx_externProto" "scalar" "scalar" externProto.prototype := trivial
/--
error: verified_extern: the prototype `VerifiedExternTests.Reject.externProto.prototype` has a compiler override (`@[extern]`)
-/
#guard_msgs in
@[verified_extern externProto.spec] def externProto := externProto.prototype

-- Symbols.
theorem badSym.spec : TestImpl "_vx_bad" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: the symbol `_vx_bad` is not allowed: it begins with an underscore, which C17 7.1.3 reserves at file scope
-/
#guard_msgs in
@[verified_extern badSym.spec] def badSym := f.prototype

theorem leanSym.spec : TestImpl "lean_inc" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: the symbol `lean_inc` is not allowed: names beginning with `lean_` are Lean's
-/
#guard_msgs in
@[verified_extern leanSym.spec] def leanSym := f.prototype

-- A symbol bound in an imported module (`VerifiedExternTests.Attr`).
theorem dupSym.spec : TestImpl "vx_add" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: the symbol `vx_add` is already bound to `VerifiedExternTests.Accept.add`
-/
#guard_msgs in
@[verified_extern dupSym.spec] def dupSym := f.prototype

-- A symbol bound earlier in this module.
theorem first.spec : TestImpl "vx_first" "scalar" "scalar" f.prototype := trivial
@[verified_extern first.spec] def first := f.prototype
theorem second.spec : TestImpl "vx_first" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: the symbol `vx_first` is already bound to `VerifiedExternTests.Reject.first`
-/
#guard_msgs in
@[verified_extern second.spec] def second := f.prototype

-- Ownership: the statement says borrowed, the compiler passes owned (no `@&`).
def size.prototype (b : ByteArray) : UInt64 := b.size.toUInt64
theorem size.spec : TestImpl "vx_size" "borrowed" "scalar" size.prototype := trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.size.spec` states the ownership list [borrowed], but the compiler passes the arguments of `VerifiedExternTests.Reject.size` as [owned] (`(obj, owned) → UInt64`)
-/
#guard_msgs in
@[verified_extern size.spec] def size := size.prototype

-- The result: the statement says scalar, the compiler returns an object.
def id'.prototype (b : ByteArray) : ByteArray := b
theorem id'.spec : TestImpl "vx_id" "owned" "scalar" id'.prototype := trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.id'.spec` states a scalar result, but the compiler returns owned (`(obj, owned) → obj`)
-/
#guard_msgs in
@[verified_extern id'.spec] def id' := id'.prototype

-- Only erased parameters.
def onlyProof.prototype (_h : 1 = 1) : UInt64 := 0
theorem onlyProof.spec : TestImpl "vx_onlyProof" "erased" "scalar" onlyProof.prototype := trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.onlyProof` has an unsupported IR signature: all its parameters are erased, so its C function has none
-/
#guard_msgs in
@[verified_extern onlyProof.spec] def onlyProof := onlyProof.prototype

-- The platform premise on a signature without `USize`.
theorem premised.spec : System.Platform.numBits = 64 →
    TestImpl "vx_premised" "scalar" "scalar" f.prototype := fun _ => trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.premised.spec` is stated under `System.Platform.numBits = 64`, but the IR signature has no `USize` (`VerifiedExternTests.Reject.premised` : `(UInt64, owned) → UInt64`); state it without the premise
-/
#guard_msgs in
@[verified_extern premised.spec] def premised := f.prototype

-- A proof declared as a definition.
set_option linter.defProp false in
def defProof.spec : TestImpl "vx_defProof" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.defProof.spec` must be a theorem, but it is declared as a definition
-/
#guard_msgs in
@[verified_extern defProof.spec] def defProof := f.prototype

-- `@[macro_inline]` on the declaration.
theorem inlined.spec : TestImpl "vx_inlined" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.inlined` has `@[macro_inline]`, which inlines it into its callers
-/
#guard_msgs in
@[macro_inline, verified_extern inlined.spec] def inlined := f.prototype

-- A declaration named like a boxed variant.
theorem boxed.spec : TestImpl "vx_boxed" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.boxed._boxed` must not be named `_boxed`, the suffix of Lean's boxed variants
-/
#guard_msgs in
@[verified_extern boxed.spec] def boxed._boxed := f.prototype

-- A symbol outside the backend's verified prefix.
theorem noPrefix.spec : TestImpl "fnv1a" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: the symbol `fnv1a` is not allowed: the backend's symbols must begin with `vx_` and continue after it
-/
#guard_msgs in
@[verified_extern noPrefix.spec] def noPrefix := f.prototype

-- The attribute applied after the definition was compiled.
theorem late.spec : TestImpl "vx_late" "scalar" "scalar" f.prototype := trivial
def late := f.prototype
/--
error: verified_extern: `VerifiedExternTests.Reject.late` has already been compiled; put `@[verified_extern VerifiedExternTests.Reject.late.spec]` on its definition
-/
#guard_msgs in
attribute [verified_extern late.spec] late

-- A noncomputable definition.
theorem nc.spec : TestImpl "vx_nc" "scalar" "scalar" f.prototype := trivial
/--
error: verified_extern: `VerifiedExternTests.Reject.nc` is noncomputable, so it is never compiled
-/
#guard_msgs in
@[verified_extern nc.spec] noncomputable def nc := f.prototype

-- A rejected declaration leaves nothing behind.
run_meta do
  for n in [``sorried, ``axiomatic, ``size, ``second, ``late, ``nc] do
    if (← getEnv).contains (manifestName n) then throwError "{n} left a manifest"
    if isExtern (← getEnv) n then throwError "{n} was registered as an extern"

end VerifiedExternTests.Reject
