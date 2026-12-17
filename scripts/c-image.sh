#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The C backend's image check and replay (c/lakefile.lean, PLAN.md *Merged image check and
# replay*), milestone 1 at the `clang` level, on stand-ins (decision 9 a). Run in c/ after
# `lake build verified_extern_c_read verified_extern_c_units verified_extern_c_imagecheck
# verified_extern_c_replay c_examples_demo c_examples_difftest c_examples_unreferenced`.
# - `c_examples_demo`, `c_examples_difftest` and `c_examples_unreferenced` are image-checked and
#   replay-checked, and each checked image runs with exit status 0 (the difftest with no
#   disagreement); the checked link has `BIND_NOW`, and keeps the section of `vx_xorshift64`,
#   which `c_examples_unreferenced` never calls and Lake's own link (`--gc-sections`) drops.
# - Must fail, each with its message:
#   - a unit object changed after the facet compiled it: the checker, run again on the saved
#     request with the object replaced by a changed copy (in a scratch copy of the image check's
#     directory: nothing under `.lake/build` is written by hand);
#   - an image changed after the check: the replay of a scratch copy of the image record;
#   - a library with a C binding but without the `verified_extern.o` facet (`c_missing_facet`):
#     the link, before the linker runs (a throwaway build);
#   - a spec proved from a theorem the kernel never checked (`c_skip_kernel`): it passes the image
#     check, and the replay refuses it (a throwaway build).
# The attribute's and the facet's must-fail fixtures (among them a non-standard axiom, an
# override in a later module and a mismatched symbol) are scripts/c-backend.sh's.
# Exit status: 0 if every check passes, 1 otherwise.
set -euo pipefail
cd "$(dirname "$0")/../c"
fails=0
fail() { echo "c-image: $*" >&2; fails=$((fails + 1)); }
has() { printf '%s\n' "$1" | grep -F -- "$2" >/dev/null; }
tmp=$(mktemp -d /var/tmp/c-image.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
img() { echo ".lake/build/verified_extern/image/verified_extern_c/$1"; }

# The examples: image check, replay, and the checked image runs.
for exe in c_examples_demo c_examples_difftest c_examples_unreferenced; do
  if out=$(lake run verified_extern_imagecheck "$exe" 2>&1) && has "$out" "\`$exe\` is image-checked"; then
    echo "c-image: $exe: image-checked"
  else
    fail "$exe was not image-checked:"; printf '%s\n' "$out" >&2; continue
  fi
  if out=$(lake run verified_extern_replay --image "$exe" 2>&1) && has "$out" "\`$exe\` is replay-checked"; then
    echo "c-image: $exe: replay-checked"
  else
    fail "$exe was not replay-checked:"; printf '%s\n' "$out" >&2
  fi
  if out=$("$(img "$exe")/elf/$exe" 2>&1); then echo "c-image: the checked $exe exits with 0"
  else fail "the checked $exe failed:"; printf '%s\n' "$out" >&2; fi
  if [ "$exe" = c_examples_difftest ]; then
    has "$out" "verified_extern_difftest: 4 bindings, 0 with disagreements" ||
      fail "the checked c_examples_difftest did not report 4 bindings with 0 disagreements"
  fi
  readelf -d "$(img "$exe")/elf/$exe" | grep -E '\(FLAGS\) +BIND_NOW' >/dev/null ||
    fail "the checked $exe is not linked with -z now"
done
# The checked link keeps a verified section that nothing references; Lake's own link drops it.
if nm .lake/build/bin/c_examples_unreferenced | grep -E ' vx_xorshift64$' >/dev/null; then
  fail "Lake's own link of c_examples_unreferenced kept vx_xorshift64, so this test shows nothing"
fi
if nm "$(img c_examples_unreferenced)/elf/c_examples_unreferenced" | grep -E ' [tT] vx_xorshift64$' >/dev/null; then
  echo "c-image: the checked link keeps the unreferenced vx_xorshift64 (Lake's own link drops it)"
else
  fail "the checked c_examples_unreferenced does not define vx_xorshift64"
fi

# A scratch copy of the demo's image check: its request, with every path under its directory
# moved to the copy. The checker accepts it again, and the replay accepts the copy's record.
d=$(img c_examples_demo)
abs=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["dir"])' "$d/request.json")
checker=.lake/build/bin/verified_extern_c_imagecheck
cp -r "$d" "$tmp/demo"
rm -f "$tmp/demo/image.json" "$tmp/demo/replay.json"
sed "s|$abs/|$tmp/demo/|g; s|\"$abs\"|\"$tmp/demo\"|g" "$d/request.json" > "$tmp/demo/request.json"
if out=$("$checker" "$tmp/demo/request.json" 2>&1); then echo "c-image: the checker accepts the copied request"
else fail "the checker refused the copied request:"; printf '%s\n' "$out" >&2; fi
if out=$(lake run verified_extern_replay --image c_examples_demo --record "$tmp/demo/image.json" 2>&1) &&
    has "$out" "\`c_examples_demo\` is replay-checked"; then
  echo "c-image: the replay accepts the copied image record"
else
  fail "the replay refused the copied image record:"; printf '%s\n' "$out" >&2
fi

# MUST FAIL: the image changed after the check.
cp "$tmp/demo/elf/c_examples_demo" "$tmp/demo.orig"
printf 'x' >> "$tmp/demo/elf/c_examples_demo"
want="the checked image $tmp/demo/elf/c_examples_demo no longer has the SHA-256 its image record lists"
if out=$(lake run verified_extern_replay --image c_examples_demo --record "$tmp/demo/image.json" 2>&1); then
  fail "the replay accepted a changed image"
elif has "$out" "$want"; then echo "c-image: a changed image: the replay refuses it"
else fail "the replay refused a changed image, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
[ ! -e "$tmp/demo/replay.json" ] || fail "the refused replay left replay.json"
cp "$tmp/demo.orig" "$tmp/demo/elf/c_examples_demo"

# MUST FAIL: a unit object changed after the facet compiled it (a changed copy in its place).
o=$(grep -o '"[^"]*/Examples\.Fnv1a/verified_extern\.o"' "$tmp/demo/request.json" | head -n 1 | tr -d '"')
cp "$o" "$tmp/fnv1a.o"
printf '\0' >> "$tmp/fnv1a.o"
sed "s|\"$o\"|\"$tmp/fnv1a.o\"|" "$tmp/demo/request.json" > "$tmp/tampered.json"
want="the unit object $tmp/fnv1a.o of \`Examples.Fnv1a\` does not have the SHA-256 its facet recorded"
if out=$("$checker" "$tmp/tampered.json" 2>&1); then fail "the checker accepted a changed unit object"
elif has "$out" "$want"; then echo "c-image: a changed unit object: the image check refuses it"
else fail "the checker refused a changed unit object, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
[ ! -e "$tmp/demo/image.json" ] || fail "the refused image check left image.json"

# MUST FAIL: the missing facet, a throwaway build.
want="verified_extern: \`Missing.Binding\` has C bindings (\`vx_missing_quadruple\`), but the library \`CMissingFacet\` (package \`verified_extern_c\`) does not compile their units: its \`nativeFacets\` do not include the facet \`verified_extern.o\`, so the executable \`c_missing_facet\` would not link their C code"
if out=$(LAKE_ARTIFACT_CACHE=false lake build c_missing_facet 2>&1); then fail "c_missing_facet linked"
elif has "$out" "$want" && has "$out" '#[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]'; then
  echo "c-image: a missing facet: refused before the link, with the lakefile lines"
else fail "c_missing_facet failed, but not with the missing-facet diagnosis:"; printf '%s\n' "$out" >&2; fi

# MUST FAIL the replay: a spec proved from a theorem the kernel never checked, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake run verified_extern_imagecheck c_skip_kernel 2>&1) &&
    has "$out" "\`c_skip_kernel\` is image-checked"; then
  echo "c-image: c_skip_kernel: image-checked (nothing before the replay sees the unchecked proof)"
else
  fail "c_skip_kernel was not image-checked:"; printf '%s\n' "$out" >&2
fi
want="verified_extern_replay: SkipKernel.Binding: the kernel rejected a declaration in the closure of the bindings of \`SkipKernel.Binding\`: while replaying declaration 'SkipKernel.bogus'"
if out=$(LAKE_ARTIFACT_CACHE=false lake run verified_extern_replay --image c_skip_kernel 2>&1); then
  fail "the replay accepted c_skip_kernel"
elif has "$out" "$want"; then echo "c-image: c_skip_kernel: the replay refuses SkipKernel.bogus"
else fail "the replay refused c_skip_kernel, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
[ ! -e "$(img c_skip_kernel)/replay.json" ] || fail "the refused replay of c_skip_kernel left replay.json"

if [ "$fails" -ne 0 ]; then echo "c-image: $fails check(s) failed" >&2; exit 1; fi
echo "c-image: ok"
