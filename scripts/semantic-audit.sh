#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The semantic audit (scripts/AxiomAudit.lean) of one built Lake project:
# `semantic-audit.sh <dir> [--prefix P]... <root>...` imports every module of the project's Lean
# sources under the given roots, except the must-fail fixtures (scripts/audit-exempt), and checks
# every declaration under the roots; `--prefix` names the verified prefixes whose externs a
# backend's reader checks. A source's module name is its path from the first directory named by
# a root's first component (so a Lake `srcDir` is skipped). Run after building the modules.
# Exit status: 0 clean, 1 a problem, 2 an error.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
dir=$(cd "$1" && pwd); shift
case "$dir/" in "$root"/*) ;; *) echo "semantic-audit: $dir is not in the repository" >&2; exit 2 ;; esac
rel=${dir#"$root"}; rel=${rel#/}
pre=()
while [ "${1:-}" = "--prefix" ]; do pre+=(--prefix "$2"); shift 2; done
[ "$#" -gt 0 ] || { echo "usage: semantic-audit.sh <dir> [--prefix P]... <root>..." >&2; exit 2; }
cd "$root"
exempt=$(cat "$here/audit-exempt")
list=$(mktemp)
trap 'rm -f "$list"' EXIT
if ! git ls-files -z --cached --others --exclude-standard -- "${rel:-.}/*.lean" > "$list"; then
  echo "semantic-audit: git ls-files failed" >&2; exit 2
fi
mods=()
while IFS= read -r -d '' f; do
  if [[ "$f" =~ $exempt ]]; then continue; fi
  p=${f#"$rel"/}; p=${p%.lean}; m=.${p//\//.}
  for r in "$@"; do
    first=${r%%.*}
    # The module name starts at the path component `first`.
    case "$m" in
      *".$first."* | *".$first") m=$first${m#*".$first"} ;;
      *) continue ;;
    esac
    if [ "$m" = "$r" ] || [[ "$m" == "$r".* ]]; then mods+=("$m"); break; fi
    m=.${p//\//.}
  done
done < "$list"
[ "${#mods[@]}" -gt 0 ] || { echo "semantic-audit: no modules under $* in $rel" >&2; exit 2; }
echo "semantic-audit: ${#mods[@]} modules: ${mods[*]}"
cd "$dir"
lake env lean --run "$here/AxiomAudit.lean" "${pre[@]}" "$@" -- "${mods[@]}"
