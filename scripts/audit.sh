#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The forbidden-construct audit (PLAN.md, *Ground rules*): no `sorry`, `admit`, `axiom`,
# project `@[extern]`, `@[implemented_by]` or native evaluation in this repository's Lean sources.
# Axioms of theorems are checked by `#print axioms` under `#guard_msgs` in the builds.
set -eu
cd "$(dirname "$0")/.."
files=$(git ls-files --cached --others --exclude-standard '*.lean' | grep -v '^\.lake/' || true)
[ -n "$files" ] || exit 0
pat='\bsorry\b|\badmit\b|^\s*(private\s+|protected\s+)?axiom\b|@\[\s*extern\b|implemented_by|native_decide|\bofReduceBool\b|\bLean\.trustCompiler\b'
if grep -nE "$pat" $files; then
  echo "audit: forbidden construct (above)" >&2
  exit 1
fi
echo "audit: ok ($(echo "$files" | wc -l) files)"
