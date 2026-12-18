#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The pinned `lean-cc` of the `lvcc` compiler (milestone 1b). Builds `lean-cc` from
# kim-em/lean-verified-c-compiler at the commit in `c/lean-cc-rev`, from a fresh checkout of that
# commit with its own `lean-toolchain` (elan selects it; this repository's toolchain is not
# changed), and installs it at the one path the `verified_extern.o` facet reads:
#
#   c/.lake/lean-cc/<rev>/lean-cc        the executable (mode 0555)
#   c/.lake/lean-cc/<rev>/pin.json       {"rev", "tree", "sha256", "toolchain", "version"}
#
# This script and the installation it writes are a trusted provisioning boundary: the binary is
# trusted to be the build of that commit because this script built it (trust on build). The facet
# detects a binary changed after installation (its digest is not `pin.json`'s), not a binary and
# `pin.json` replaced together, and nothing checks the binary against the commit itself.
#
# The facet takes no path or variable for `lean-cc`: it runs that file only, after checking that
# `pin.json` names the commit of `c/lean-cc-rev` and that the file's SHA-256 is `pin.json`'s, and
# that every AST record the file writes names that digest (`producer.executableSha256`).
#
# Usage: scripts/lean-cc-pin.sh [--repo <git url or local clone>] [--check]
#   --repo   where to fetch the commit from (default: the GitHub repository); a local clone is
#            used with `git clone --shared`, read-only.
#   --check  only verify an existing installation (exit 1 if it is missing or does not match).
# The checkout is removed after the build; Lake's artifact cache (LAKE_ARTIFACT_CACHE) keeps the
# build outputs, so a rebuild at the same commit is quick.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
repo=https://github.com/kim-em/lean-verified-c-compiler
check=0
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) repo="$2"; shift 2 ;;
    --check) check=1; shift ;;
    *) echo "lean-cc-pin: unknown argument $1" >&2; exit 2 ;;
  esac
done
rev="$(tr -d '[:space:]' < "$root/c/lean-cc-rev")"
case "$rev" in
  *[!0-9a-f]* | "") echo "lean-cc-pin: c/lean-cc-rev is not a commit hash" >&2; exit 2 ;;
esac
[ "${#rev}" -eq 40 ] || { echo "lean-cc-pin: c/lean-cc-rev is not a full commit hash" >&2; exit 2; }
dest="$root/c/.lake/lean-cc/$rev"

verify() {
  # A regular, executable file, not a symbolic link (the facet refuses one).
  [ -f "$dest/lean-cc" ] && [ ! -L "$dest/lean-cc" ] && [ -x "$dest/lean-cc" ] || return 1
  [ -f "$dest/pin.json" ] && [ ! -L "$dest/pin.json" ] || return 1
  local want got pinrev
  want=$(jq -r .sha256 "$dest/pin.json")
  pinrev=$(jq -r .rev "$dest/pin.json")
  got=$(sha256sum "$dest/lean-cc" | cut -d' ' -f1)
  [ "$pinrev" = "$rev" ] && [ "$want" = "$got" ]
}

if verify; then
  echo "lean-cc-pin: $dest/lean-cc is lean-cc at $rev ($(jq -r .sha256 "$dest/pin.json"))"
  exit 0
fi
if [ "$check" = 1 ]; then
  echo "lean-cc-pin: no usable lean-cc at $rev in $dest (a regular executable file with a matching pin.json); run scripts/lean-cc-pin.sh" >&2
  exit 1
fi

# The build, in a scratch directory outside /tmp (RAM on shared hosts).
work=$(mktemp -d "${VX_SCRATCH:-/var/tmp}/lean-cc-pin.XXXXXX")
trap 'rm -rf "$work"' EXIT
rm -rf "$dest"
if [ -d "$repo" ]; then
  git clone --quiet --shared --no-checkout "$repo" "$work/src"
else
  git clone --quiet --no-checkout "$repo" "$work/src"
fi
git -C "$work/src" -c advice.detachedHead=false checkout --quiet "$rev"
[ "$(git -C "$work/src" rev-parse HEAD)" = "$rev" ] || { echo "lean-cc-pin: checkout failed" >&2; exit 1; }
toolchain="$(tr -d '[:space:]' < "$work/src/lean-toolchain")"
tree="$(git -C "$work/src" rev-parse "$rev^{tree}")"
# Unset what would change which compiler builds lean-cc or how, and select the commit's own
# toolchain explicitly (an `ELAN_TOOLCHAIN` override would otherwise win over its lean-toolchain).
(cd "$work/src" && env -u LEAN_CC -u LEAN_AR -u LAKE_OVERRIDE_LEAN -u ELAN_TOOLCHAIN \
  lake "+$toolchain" build lean-cc)
exe="$work/src/.lake/build/bin/lean-cc"
version="$("$exe" --version | head -n 1)"
mkdir -p "$dest"
cp "$exe" "$dest/lean-cc.tmp"
chmod 0555 "$dest/lean-cc.tmp"
mv "$dest/lean-cc.tmp" "$dest/lean-cc"
sha=$(sha256sum "$dest/lean-cc" | cut -d' ' -f1)
jq -n --arg rev "$rev" --arg tree "$tree" --arg sha256 "$sha" --arg toolchain "$toolchain" \
  --arg version "$version" \
  '{rev: $rev, tree: $tree, sha256: $sha256, toolchain: $toolchain, version: $version}' \
  > "$dest/pin.json"
verify || { echo "lean-cc-pin: the installed lean-cc does not verify" >&2; exit 1; }
echo "lean-cc-pin: installed lean-cc at $rev in $dest ($sha)"
