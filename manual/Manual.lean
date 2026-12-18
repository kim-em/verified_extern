/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VersoManual
import Manual.FileListing
import Manual.FirstExample

open Verso.Genre Manual

#doc (Manual) "`verified_extern`: verified C behind Lean definitions" =>
%%%
authors := ["Kim Morrison"]
shortTitle := "verified_extern"
%%%

`@[verified_extern]` binds a Lean definition to C code, together with a proof that the C, in
[lean-verified-c-compiler](https://github.com/kim-em/lean-verified-c-compiler)'s C semantics,
computes the Lean definition.
The C is compiled by clang, at the default `clang` level.

{include 1 Manual.FirstExample}
