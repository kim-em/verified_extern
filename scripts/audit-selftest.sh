#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The audit rejects each forbidden construct, in a file whose name has a space.
set -eu
cd "$(dirname "$0")/.."
f="scripts/audit selftest.lean"
trap 'rm -f "$f"' EXIT
fails=0
for t in 'theorem x : True := sorry' 'theorem x : True := by admit' 'axiom y : False' \
    '@[inline, extern "lean_uint64_add"] def x := 1' '@[implemented_by g] def x := 1' \
    'attribute [extern "a"] x' 'attribute [implemented_by g] x' \
    'example : 1 = 1 := by native_decide' 'example : 1 = 1 := by decide +native'; do
  printf '%s\n' "$t" > "$f"
  if scripts/audit.sh >/dev/null 2>&1; then echo "audit-selftest: not rejected: $t" >&2; fails=1; fi
done
rm -f "$f"
scripts/audit.sh >/dev/null
[ "$fails" -eq 0 ] && echo "audit-selftest: ok"
