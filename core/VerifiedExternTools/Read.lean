/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternTools.Reader

/-! `verified_extern_read`: the reader with no backend validators (`core` knows no backend), so
any verified extern it finds is rejected. Each backend package builds its own reader. -/

def main (args : List String) : IO UInt32 := VerifiedExtern.Reader.main [] args
