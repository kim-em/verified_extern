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
same namespaces and the same argument positions, so that the C backend's decoder
(`VerifiedExternC.Statement`) needs no change at the swap. The swap itself is more: the backend's
import of this file and the `StandIn` library (and CI's audit of it) become lean-ffi-proofs' `c`
package; the `From` fixtures' `LeanFFI.StandIn.Mem` becomes lvcc's `VerifiedCC.C.Mem`; and every
`trivial` proof of an example becomes a real one, under the head the proof needs (upstream's
FNV-1a and SipHash-1-3 are `LeanCImplementsFrom`, which the examples here state as
`LeanCImplements`).

Not every fixture can get a real proof. The must-fail fixtures whose statements are false or
out of reach of a proof (`Reject.Undefined` binds a symbol its unit does not define, which the
real `LeanCImplements` refuses; the facet- and attribute-level `Reject.*`, `RejectLvcc.*` and
`Drift.*` fixtures generally) are meant to exercise the backend's checks, not a proof. At the
swap they move to a test-only copy of this stand-in, under a head and backend id of its own,
stating `True`, registered (with the C backend's checks) by a module that only the fixture
libraries import; the facet and the reader accept that id only in a library that opts in, so no
other binding can use it. The examples and must-build fixtures get real proofs (a must-build
fixture whose proof is out of reach may also use the test-only head). This is planned, not built.

A binding states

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
- `LeanCImplementsFrom (Inv : VerifiedCC.C.Mem → Prop) (units : List LeanCFrontend.Embed.Included)
  (sym : String) (spec : LeanFnSpec) : Prop`: four explicit arguments and no implicit ones (`Inv`
  at index 0, `units` at 1, `sym` at 2, `spec` at 3). This stand-in cannot name lvcc's
  `VerifiedCC.C.Mem`, so `Inv` is over a stand-in type, `LeanFFI.StandIn.Mem`, at the same
  position; a binding's `Inv` names lvcc's memory after the swap.

The real `LeanCImplements units sym spec` states that the units' slice intake rejects nothing, that
`sym` has exactly one definition in them, and that, for every admissible image area, they implement
`spec` at `sym` for a Lean caller in `lean-verified-c-compiler`'s C semantics (`C.CImplements`). The
real `LeanCImplementsFrom Inv units sym spec` states the same relative to the memory invariant
`Inv`. `C.CImplementsFrom` (lvcc `00d3b2ff`, `VerifiedCCSpec/C/CallSpec.lean`) does not ask for
`Inv` at the waiting memory before the call: it covers a call in only if `Inv` (upstream:
`Mem.EnvClosed ∧ Inv`) holds in every memory the call's own environment operations (the `ops` of its
`callIn`, every outcome `EnvOps` permits) can produce; with no operations, that is the entry memory.
In return it re-establishes `Inv` at each handoff to the environment inside the invocation that
`Yields` (an external call, or an `asm` block that may access memory beyond its operands, nested
callbacks' included), whether or not the environment's contract lets it call back there, and after
the invocation's return (`KeepsInv`). Plain `C.CImplements` does not hold of bodies with locals or
internal calls at the pinned lvcc (lvcc #799), so such bindings state `LeanCImplementsFrom`, with
lvcc #799's interim invariants (`ConsBelowFn L`, of the link `L`, or a constant such as
`ConsBelow`). A `From` binding's guarantee is conditional on that condition on `Inv` at each call:
an assumption its user takes on, which nothing here checks.

This stand-in states nothing (`LeanCImplements` and `LeanCImplementsFrom` are `True`), and its
`LeanFnSpec` keeps the signature only: everything built on it checks the plumbing, not a proof.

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

namespace StandIn

/-- STAND-IN for lvcc's `VerifiedCC.C.Mem`, the C memory that `LeanCImplementsFrom`'s invariant
is about. -/
opaque Mem : Type

end StandIn

/-- STAND-IN: states nothing. -/
def LeanCImplementsFrom (_Inv : StandIn.Mem → Prop) (_units : List LeanCFrontend.Embed.Included)
    (_sym : String) (_spec : LeanFnSpec) : Prop := True

/-- STAND-IN: states nothing. -/
def LeanCImplements (_units : List LeanCFrontend.Embed.Included) (_sym : String)
    (_spec : LeanFnSpec) : Prop := True

end LeanFFI
