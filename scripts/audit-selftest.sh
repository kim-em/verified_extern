#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The audit rejects each forbidden construct (status 1, not a scan error), in a file whose name
# has a space and a newline.
set -euo pipefail
cd "$(dirname "$0")/.."
f=$'scripts/audit self\ntest.lean'
trap 'rm -f "$f"' EXIT
fails=0
cases=('theorem x : True := sorry' 'theorem x : True := by admit' 'axiom y : False'
  'private axiom y : False'
  '@[inline, extern "lean_uint64_add"] def x := 1' '@[implemented_by g] def x := 1'
  $'@[inline,\n  extern "a"] def x := 1' 'attribute [extern "a"] x' $'attribute [\n  extern "a"] x'
  'attribute [implemented_by g] x' 'example : 1 = 1 := by native_decide'
  'example : 1 = 1 := by decide +native' 'example : 1 = 1 := by decide (native := true)')
for t in "${cases[@]}"; do
  printf '%s\n' "$t" > "$f"
  set +e; scripts/audit.sh >/dev/null 2>&1; rc=$?; set -e
  if [ "$rc" -ne 1 ]; then echo "audit-selftest: status $rc, not 1, for: $t" >&2; fails=1; fi
done
rm -f "$f"
scripts/audit.sh >/dev/null
[ "$fails" -eq 0 ] && echo "audit-selftest: ok"
