#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# Regenerates mix.s from mix.c with `lean-cc -O2 -S` (LEAN_CC, default `lean-cc`), unedited.
# lean-cc's unit record (`.note.vcc.unit`) holds the source's canonical path, so the compile runs
# on a copy at a fixed absolute path; the record then holds no working directory (it is `/`),
# and the output does not depend on where this repository is checked out. The fixed directory is
# held under a lock (`flock`), so concurrent runs on one host do not share it. The path is fixed,
# so one user at a time owns it: a lock or directory left by another user is reported, not shared
# (a world-writable directory at a fixed `/tmp` path would let another user swap the source).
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
# The lock must be absent or a regular file of this user's (not a link, nor a FIFO, whose open
# would block) before it is opened for appending (never truncated), and still be one after.
lockok() { [ ! -L "$dir.lock" ] && [ -f "$dir.lock" ] && [ -O "$dir.lock" ]; }
if [ -e "$dir.lock" ] || [ -L "$dir.lock" ]; then
  lockok || { echo "regenerate.sh: $dir.lock is not this user's regular file; remove it" >&2; exit 1; }
fi
exec 9>>"$dir.lock"
if ! lockok; then
  echo "regenerate.sh: $dir.lock belongs to another user; remove it or run as that user" >&2; exit 1
fi
flock 9
if [ -e "$dir" ] && [ ! -O "$dir" ]; then
  echo "regenerate.sh: $dir belongs to another user; remove it or run as that user" >&2; exit 1
fi
rm -rf "$dir"
# Created exclusively (`mkdir` without `-p` fails if it exists) and private to this user.
mkdir -m 700 "$dir"
cp mix.c "$dir/mix.c"
tmp=$(mktemp mix.s.XXXXXX)
trap 'rm -f "$tmp"' EXIT
"$cc" -O2 -S "$dir/mix.c" -o "$tmp"
chmod 644 "$tmp"
mv "$tmp" mix.s
rm -rf "$dir"
