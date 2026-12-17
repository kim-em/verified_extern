#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The forbidden-construct audit (PLAN.md, *Ground rules*): no `sorry`, `admit`, `axiom`,
# project `@[extern]`, `@[implemented_by]` or native evaluation in this repository's Lean sources.
# Axioms of theorems are checked by `#print axioms` under `#guard_msgs` in the builds.
# The one exception is the attribute's must-fail fixtures, which contain these on purpose.
# Attributes are matched as syntax in any position of `@[...]` or `attribute [...]`, but not
# inside backticks (documentation and messages). A file that cannot be read fails the audit.
set -eu
cd "$(dirname "$0")/.."
exempt='core/tests/VerifiedExternTests/Reject.lean'
pat='\bsorry\b|\badmit\b|^\s*(private\s+|protected\s+|noncomputable\s+)?axiom\b'
pat="$pat"'|(^|[^`])@\[[^]`]*\b(extern|implemented_by)\b|\battribute\s*\[[^]]*\b(extern|implemented_by)\b'
pat="$pat"'|native_decide|\+native\b|\bofReduceBool\b|\bofReduceNat\b|\bLean\.trustCompiler\b'
list=$(mktemp)
trap 'rm -f "$list"' EXIT
git ls-files -z --cached --others --exclude-standard -- '*.lean' |
  tr '\0' '\n' | grep -v '/\.lake/' | grep -vxF "$exempt" > "$list" || true
n=0
bad=0
while IFS= read -r f; do
  n=$((n + 1))
  if [ ! -r "$f" ]; then echo "audit: cannot read $f" >&2; exit 2; fi
  set +e
  grep -nE -- "$pat" "$f" | sed "s|^|$f:|"
  rc=$?
  grep -qE -- "$pat" "$f"
  rc=$?
  set -e
  case $rc in
    0) bad=1 ;;
    1) ;;
    *) echo "audit: grep failed on $f" >&2; exit 2 ;;
  esac
done < "$list"
if [ "$bad" -ne 0 ]; then echo "audit: forbidden construct (above)" >&2; exit 1; fi
echo "audit: ok ($n files)"
