/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
module

public import VerifiedExternTests.ModDef
import VerifiedExtern.Info

/-! `#extern_info` on a verified extern imported from another `module`. -/

/--
info: VerifiedExternTests.ModDef.dbl
  symbol: vx_dbl
  backend: VerifiedExternTests.test
  signature: (UInt64, owned) → UInt64
  ownership: [scalar] → scalar
  C prototype: uint64_t vx_dbl(uint64_t);
  spec: VerifiedExternTests.ModDef.dbl.spec
  prototype: VerifiedExternTests.ModDef.dbl.prototype
  module: VerifiedExternTests.ModDef
  compiler: clang
  test: "yes"
-/
#guard_msgs in #extern_info VerifiedExternTests.ModDef.dbl
