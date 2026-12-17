#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The semantic audit (scripts/AxiomAudit.lean) of one built Lake project:
# `semantic-audit.sh <dir> [--src S]... [--prefix P]... <root>...` imports every module of the
# project's Lean sources under the given roots, except the must-fail fixtures
# (scripts/audit-exempt), and checks every declaration under the roots; `--prefix` names the
# verified prefixes whose externs a backend's reader checks on the same modules. A source's module
# name is its path relative to one of the Lake source directories `S` (default `.`), as Lake
# names it. Run after building the modules.
# Exit status: 0 clean, 1 a problem, 2 an error.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
dir=$(cd "$1" && pwd); shift
case "$dir/" in "$root"/*) ;; *) echo "semantic-audit: $dir is not in the repository" >&2; exit 2 ;; esac
rel=${dir#"$root"}; rel=${rel#/}
srcs=()
while [ "${1:-}" = "--src" ]; do s=${2%/}; s=${s#./}; srcs+=("$s"); shift 2; done
[ "${#srcs[@]}" -gt 0 ] || srcs=(.)
pre=()
while [ "${1:-}" = "--prefix" ]; do
  [ -n "$2" ] || { echo "semantic-audit: an empty --prefix would allow every extern" >&2; exit 2; }
  pre+=(--prefix "$2"); shift 2
done
[ "$#" -gt 0 ] || { echo "usage: semantic-audit.sh <dir> [--src S]... [--prefix P]... <root>..." >&2; exit 2; }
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
  p=${f#"$rel"/}
  for src in "${srcs[@]}"; do
    if [ "$src" = . ]; then q=$p
    else case "$p" in "$src"/*) q=${p#"$src"/} ;; *) continue ;; esac
    fi
    m=${q%.lean}; m=${m//\//.}
    for r in "$@"; do
      if [ "$m" = "$r" ] || [[ "$m" == "$r".* ]]; then mods+=("$m"); break 2; fi
    done
  done
done < "$list"
[ "${#mods[@]}" -gt 0 ] || { echo "semantic-audit: no modules under $* in $rel" >&2; exit 2; }
echo "semantic-audit: ${#mods[@]} modules: ${mods[*]}"
cd "$dir"
lake env lean --run "$here/AxiomAudit.lean" "${pre[@]}" "$@" -- "${mods[@]}"
