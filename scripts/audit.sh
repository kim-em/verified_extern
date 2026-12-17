#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The textual forbidden-construct pre-check (PLAN.md, *Ground rules*): no `sorry`, `admit`,
# `axiom`, project `@[extern]`, `@[implemented_by]` or native evaluation in this repository's Lean
# sources, except the must-fail fixtures (scripts/audit-exempt). Each file is scanned whole by
# scripts/audit-scan.pl, after comments and literal contents become spaces. Text cannot follow
# every spelling Lean accepts, so the gate is the semantic audit of the built modules
# (scripts/semantic-audit.sh), which checks every declaration's axioms; this check is fast and
# runs before any build. Exit status: 0 clean, 1 a forbidden construct, 2 an error (a file that
# cannot be read, or `git ls-files` failing).
set -euo pipefail
cd "$(dirname "$0")/.."
exempt=$(cat scripts/audit-exempt)
list=$(mktemp)
trap 'rm -f "$list"' EXIT
if ! git ls-files -z --cached --others --exclude-standard -- '*.lean' > "$list"; then
  echo "audit: git ls-files failed" >&2; exit 2
fi
n=0
bad=0
while IFS= read -r -d '' f; do
  case "$f" in */.lake/*) continue ;; esac
  if [[ "$f" =~ $exempt ]]; then continue; fi
  n=$((n + 1))
  set +e
  perl scripts/audit-scan.pl "$f"
  rc=$?
  set -e
  case $rc in
    0) ;;
    1) bad=1 ;;
    *) echo "audit: cannot read $f" >&2; exit 2 ;;
  esac
done < "$list"
if [ "$bad" -ne 0 ]; then echo "audit: forbidden construct (above)" >&2; exit 1; fi
echo "audit: ok ($n files)"
