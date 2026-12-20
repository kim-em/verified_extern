/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import LeanCFrontendEmbed

/-!
# STAND-IN for `lean-ffi-proofs` milestone 1 (`LeanCImplements`)

**Not for merging.** Decision 9 (a): the C backend is built ahead of its producers against
stand-ins shaped like their planned interfaces; this one is replaced by the real one when it is
published (STATUS.md, *Waiting on*), and this file is deleted.

It has the real one's final shape (lean-ffi-proofs decision 18 a), with the same names in the
same namespaces, so that the swap is: delete this file and its library, and require
lean-ffi-proofs' `c` package. A binding states

```
LeanFFI.LeanCImplements [u] "vx_f" (LeanFFI.LeanFnSpec.of ⟨[.uint64], .uint64⟩ f)
```

- `LeanCImplements (units : List LeanCFrontend.Embed.Included) (sym : String)
  (spec : LeanFnSpec) : Prop`: three explicit arguments and no implicit ones (`units` at index 0,
  `sym` at 1, `spec` at 2);
- `LeanFnSpec.of (sig : LeanSig) (f : sig.Fn) : LeanFnSpec`: `sig` at index 0, `f` at 1;
- `LeanSig` (`args`, `res`), of `LeanTy`s, Lean's unboxed scalars (`LeanTy.type`), and
  `LeanSig.Fn`, the type of the Lean function a signature describes:
  `LeanSig.Fn ⟨[.uint64], .uint64⟩` is `UInt64 → UInt64`.

The real `LeanCImplements units sym spec` states that the units' slice intake rejects nothing,
that `sym` has exactly one definition in them, and that, for every admissible image area, they
implement `spec` at `sym` for a Lean caller in `lean-verified-c-compiler`'s C semantics
(`C.CImplements`). Upstream also has `LeanCImplementsFrom Inv units sym spec`, relative to a
memory invariant `Inv`, for bodies that declare locals; the C backend does not read it yet, so it
has no stand-in here.

This stand-in states nothing (`LeanCImplements` is `True`), and its `LeanFnSpec` keeps the
signature only: everything built on it checks the plumbing, not a proof.

**The module system.** Like the real one, this file is not a `module`: it names lean-c-frontend's
`Embed.Included`, and the frontend's files are not modules. So no `module` can import it: the C
backend's decoder (`VerifiedExternC.Statement`, a `module`) names these constants without
importing them, and the backend's registration (`VerifiedExternC.Backend`, not a `module`) imports
it.
-/

namespace LeanFFI

/-- The ABI types of a milestone-1 signature: Lean's unboxed scalars. A `Bool` is a `uint8_t`, a
`USize` a `size_t` and a `Float` a `double`. -/
inductive LeanTy where
  | uint8
  | uint16
  | uint32
  | uint64
  | usize
  | bool
  | float
  deriving DecidableEq, Repr, Inhabited

namespace LeanTy

/-- The Lean type. -/
@[reducible] def type : LeanTy → Type
  | uint8 => UInt8
  | uint16 => UInt16
  | uint32 => UInt32
  | uint64 => UInt64
  | usize => USize
  | bool => Bool
  | float => Float

/-- A curried function of arguments of the types `ts`, with result `β`. -/
@[reducible] def Fn : List LeanTy → Type → Type
  | [], β => β
  | t :: ts, β => t.type → Fn ts β

end LeanTy

/-- A milestone-1 signature: the C arguments after erasure and the result, each an unboxed
scalar. -/
structure LeanSig where
  args : List LeanTy
  res : LeanTy
  deriving DecidableEq, Repr

/-- The type of the Lean function a signature describes: `sig.args` curried, to `sig.res`. -/
@[reducible] def LeanSig.Fn (sig : LeanSig) : Type := LeanTy.Fn sig.args sig.res.type

/-- STAND-IN: a Lean function specification. The real one holds the ownership list, the
precondition, the postcondition and the permitted process ends; this one only the signature. -/
structure LeanFnSpec where
  sig : LeanSig

/-- STAND-IN: the spec of the Lean function `f` at the signature `sig`. It forgets `f`. -/
def LeanFnSpec.of (sig : LeanSig) (_f : sig.Fn) : LeanFnSpec := ⟨sig⟩

/-- STAND-IN: states nothing. -/
def LeanCImplements (_units : List LeanCFrontend.Embed.Included) (_sym : String)
    (_spec : LeanFnSpec) : Prop := True

end LeanFFI
