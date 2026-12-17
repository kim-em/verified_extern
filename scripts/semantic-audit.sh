#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The semantic audit (scripts/AxiomAudit.lean) of one built Lake project: `semantic-audit.sh <dir>
# <root>...` imports every module of the project's Lean sources under the given roots, except the
# audit's must-fail fixtures (scripts/audit-exempt), and checks every declaration under the roots.
# Run after building the project's modules. Exit status: 0 clean, 1 a problem, 2 an error.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=$1; shift
cd "$here/.."
exempt=$(cat "$here/audit-exempt")
mods=()
while IFS= read -r -d '' f; do
  if [[ "$f" =~ $exempt ]]; then continue; fi
  rel=${f#"$dir"/}
  m=${rel%.lean}; m=${m//\//.}
  for r in "$@"; do
    if [ "$m" = "$r" ] || [[ "$m" == "$r".* ]]; then mods+=("$m"); break; fi
  done
done < <(git ls-files -z --cached --others --exclude-standard -- "$dir/*.lean")
[ "${#mods[@]}" -gt 0 ] || { echo "semantic-audit: no modules under $* in $dir" >&2; exit 2; }
cd "$dir"
lake env lean --run "$here/AxiomAudit.lean" "$@" -- "${mods[@]}"
