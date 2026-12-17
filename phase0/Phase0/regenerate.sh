#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# Regenerates mix.s from mix.c with `lean-cc -O2 -S` (LEAN_CC, default `lean-cc`), unedited.
# lean-cc's unit record (`.note.vcc.unit`) holds the source's canonical path, so the compile runs
# on a copy at a fixed absolute path; the record then holds no working directory (it is `/`),
# and the output does not depend on where this repository is checked out. The fixed directory is
# held under a lock (`flock`), so concurrent runs on one host do not share it.
set -eu
cc=${LEAN_CC:-lean-cc}
# A path (not a bare command name, which is looked up on PATH) is resolved before the `cd`.
case $cc in
  /*) ;;
  */*) d=$(cd "$(dirname "$cc")" && pwd) || { echo "regenerate.sh: no directory for $cc" >&2; exit 1; }
       cc="$d/$(basename "$cc")" ;;
esac
cd "$(dirname "$0")"
dir=/tmp/verified_extern-phase0
exec 9>"$dir.lock"
flock 9
rm -rf "$dir"
mkdir -p "$dir"
cp mix.c "$dir/mix.c"
tmp=$(mktemp mix.s.XXXXXX)
trap 'rm -f "$tmp"' EXIT
"$cc" -O2 -S "$dir/mix.c" -o "$tmp"
chmod 644 "$tmp"
mv "$tmp" mix.s
rm -rf "$dir"
