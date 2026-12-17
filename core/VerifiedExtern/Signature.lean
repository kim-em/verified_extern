/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import Lean.Compiler.LCNF.PhaseExt
public import Lean.Compiler.LCNF.Types
public import Lean.Compiler.ExternAttr
public import Lean.Compiler.Options
public import Lean.Data.Json

/-!
# IR signatures and their classification

The IR signature of a declaration is the compiler's impure-phase signature
(`Lean.Compiler.LCNF.getImpureSignature?`): each parameter's IR type and `borrow` flag, and the
result's IR type. This is what EmitC declares and what every compiled call site follows.

`Sig.ofImpure` classifies it (PLAN.md, *IR signatures*): each parameter is
- `scalar`: an unboxed `UInt8`/`UInt16`/`UInt32`/`UInt64`/`USize`/`Float`/`Float32`;
- `borrowed`: an object (`obj` or `tobj`) passed with `borrow` set: the callee neither consumes
  nor must keep it;
- `owned`: an object passed without `borrow`: the callee consumes one reference;
- `erased`: `lcErased` (a proof, a type), which EmitC omits from an `extern` declaration;

and the result is `scalar` or `owned`. Extern parameters are owned unless written `@&`: borrow
inference skips externs. Other IR types (`tagged`, `void`) are refused here.

`Sig.cPrototype` is the declaration that EmitC writes for an extern with a `standard all` entry
(`emitFnDeclAux` at `leanprover/lean4:v4.37.0`): the result's C type, the symbol, and the C types
of the parameters other than erased ones.
-/

open Lean Compiler LCNF

public section

namespace VerifiedExtern

/-- The ownership class of a parameter (PLAN.md, *IR signatures*). `lean-ffi-proofs`' ownership
lists (`LeanFnSpec.own`) are compared with these by the backends. -/
inductive Own where
  | scalar
  | borrowed
  | owned
  | erased
  deriving DecidableEq, Repr, Inhabited

def Own.toString : Own → String
  | .scalar => "scalar"
  | .borrowed => "borrowed"
  | .owned => "owned"
  | .erased => "erased"

instance : ToString Own := ⟨Own.toString⟩

def Own.ofString? : String → Option Own
  | "scalar" => some .scalar
  | "borrowed" => some .borrowed
  | "owned" => some .owned
  | "erased" => some .erased
  | _ => none

/-- An IR type that a classified signature may contain, with its C type. -/
inductive IRTy where
  | uint8 | uint16 | uint32 | uint64 | usize | float | float32
  /-- `obj`: a pointer to an object. -/
  | object
  /-- `tobj`: a pointer to an object or a tagged scalar. -/
  | tobject
  /-- `lcErased`: no value. -/
  | erased
  deriving DecidableEq, Repr, Inhabited

namespace IRTy

/-- The IR type of an impure-phase type, if it is one of ours. -/
def ofExpr? : Expr → Option IRTy
  | ImpureType.uint8 => some .uint8
  | ImpureType.uint16 => some .uint16
  | ImpureType.uint32 => some .uint32
  | ImpureType.uint64 => some .uint64
  | ImpureType.usize => some .usize
  | ImpureType.float => some .float
  | ImpureType.float32 => some .float32
  | ImpureType.object => some .object
  | ImpureType.tobject => some .tobject
  | ImpureType.erased => some .erased
  | _ => none

/-- The name the compiler prints for it. -/
def name : IRTy → String
  | .uint8 => "UInt8" | .uint16 => "UInt16" | .uint32 => "UInt32" | .uint64 => "UInt64"
  | .usize => "USize" | .float => "Float" | .float32 => "Float32"
  | .object => "obj" | .tobject => "tobj" | .erased => "lcErased"

def ofName? (s : String) : Option IRTy :=
  [IRTy.uint8, .uint16, .uint32, .uint64, .usize, .float, .float32, .object, .tobject,
    .erased].find? (·.name == s)

/-- EmitC's `toCType`. -/
def cType : IRTy → String
  | .uint8 => "uint8_t" | .uint16 => "uint16_t" | .uint32 => "uint32_t"
  | .uint64 => "uint64_t" | .usize => "size_t" | .float => "double" | .float32 => "float"
  | .object | .tobject | .erased => "lean_object*"

def isObject : IRTy → Bool
  | .object | .tobject => true
  | _ => false

end IRTy

/-- A classified parameter. -/
structure Param where
  ty : IRTy
  borrow : Bool
  own : Own
  deriving DecidableEq, Repr, Inhabited

/-- A classified IR signature. -/
structure Sig where
  params : Array Param
  result : IRTy
  deriving DecidableEq, Repr, Inhabited

namespace Sig

/-- Classify an impure-phase signature. -/
def ofImpure (s : Signature .impure) : Except String Sig := do
  if s.params.isEmpty then
    throw "it has no parameters: Lean's C backend declares a nullary extern as a variable"
  let mut ps := #[]
  for h : i in [0:s.params.size] do
    let p := s.params[i]
    let some ty := IRTy.ofExpr? p.type.consumeMData
      | throw s!"parameter {i + 1} has the IR type `{p.type}`, which is not supported"
    let own : Own := match ty with
      | .erased => .erased
      | .object | .tobject => if p.borrow then .borrowed else .owned
      | _ => .scalar
    ps := ps.push { ty, borrow := p.borrow, own }
  if ps.all (·.own == .erased) then
    throw "all its parameters are erased, so its C function has none"
  let some result := IRTy.ofExpr? s.type.consumeMData
    | throw s!"its result has the IR type `{s.type}`, which is not supported"
  if result == .erased then
    throw "its result is erased"
  return { params := ps, result }

/-- Whether a parameter or the result is `USize` (`USize` or `ISize` in Lean). -/
def hasUSize (s : Sig) : Bool := s.result == .usize || s.params.any (·.ty == .usize)

/-- The ownership list. -/
def own (s : Sig) : Array Own := s.params.map (·.own)

/-- The result's class: `scalar` or `owned`. -/
def resultOwn (s : Sig) : Own := if s.result.isObject then .owned else .scalar

/-- The declaration EmitC writes for an extern `sym` with this signature and a `standard all`
entry. -/
def cPrototype (s : Sig) (sym : String) : String :=
  let ps := s.params.filter (·.own != .erased) |>.map (·.ty.cType)
  s!"{s.result.cType} {sym}({", ".intercalate ps.toList});"

/-- The signature in the compiler's notation, `(UInt64, owned) × (obj, borrowed) → UInt8`. -/
def text (s : Sig) : String :=
  let ps := s.params.toList.map fun p =>
    s!"({p.ty.name}, {if p.borrow then "borrowed" else "owned"})"
  s!"{" × ".intercalate ps} → {s.result.name}"

def toJson (s : Sig) : Json :=
  Json.mkObj [
    ("params", Json.arr (s.params.map fun p => Json.mkObj
      [("ty", p.ty.name), ("borrow", p.borrow), ("own", p.own.toString)])),
    ("result", s.result.name)]

def fromJson? (j : Json) : Except String Sig := do
  let ps ← (← j.getObjValAs? (Array Json) "params").mapM fun p => do
    let tyS ← p.getObjValAs? String "ty"
    let some ty := IRTy.ofName? tyS | throw s!"unknown IR type `{tyS}`"
    let ownS ← p.getObjValAs? String "own"
    let some own := Own.ofString? ownS | throw s!"unknown ownership `{ownS}`"
    return { ty, borrow := ← p.getObjValAs? Bool "borrow", own : Param }
  let rS ← j.getObjValAs? String "result"
  let some result := IRTy.ofName? rS | throw s!"unknown IR type `{rS}`"
  return { params := ps, result }

end Sig

/-- The IR signature of `decl` as the compiler gives it once `decl` is an extern with symbol
`sym`: the registration is made and `decl` compiled in a scratch environment, which is then
discarded. Compilation is not postponed there (`compiler.postponeCompile`), so that the signature
exists. -/
def irSignatureAsExtern (decl : Name) (sym : String) : CoreM (Option (Signature .impure)) :=
  withoutModifyingEnv <| withOptions (Compiler.compiler.postponeCompile.set · false) do
    match externAttr.setParam (← getEnv) decl { entries := [.standard `all sym] } with
    | .ok env => setEnv env
    | .error e => throwError "verified_extern: {e}"
    compileDecls #[decl]
    getImpureSignature? decl

end VerifiedExtern
