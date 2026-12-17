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
cd "$(dirname "$0")"
dir=/tmp/verified_extern-phase0
cc=${LEAN_CC:-lean-cc}
exec 9>"$dir.lock"
flock 9
rm -rf "$dir"
mkdir -p "$dir"
cp mix.c "$dir/mix.c"
"$cc" -O2 -S "$dir/mix.c" -o mix.s.tmp
mv mix.s.tmp mix.s
rm -rf "$dir"
