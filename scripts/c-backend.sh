#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The C backend (c/), milestone 1 at the `clang` level, on stand-ins (decision 9 a). Run in c/ after
# `lake build VerifiedExternC VerifiedExternCTools verified_extern_c_read verified_extern_c_units
# Examples c_examples_demo c_examples_difftest`.
# - The examples: the known answers (`c_examples_demo`), the difftest with no disagreement, and
#   the reader on both bindings.
# - The must-fail fixtures in c/tests/Reject: the attribute refuses a unit that `include_c` did not
#   write literally, the `lvcc` compiler and a non-scalar signature; the `verified_extern.o` facet
#   of the fixture library `CRejectFacet` refuses a definition whose type differs from EmitC's
#   prototype, an extra global definition, and a unit without the bound symbol.
# Exit status: 0 if every check passes, 1 otherwise.
set -euo pipefail
cd "$(dirname "$0")/../c"
fails=0
fail() { echo "c-backend: $*" >&2; fails=$((fails + 1)); }
has() { printf '%s\n' "$1" | grep -qF -- "$2"; }

# The examples.
if out=$(.lake/build/bin/c_examples_demo 2>&1); then echo "c-backend: c_examples_demo: $out"
else fail "c_examples_demo failed:"; printf '%s\n' "$out" >&2; fi
out=$(.lake/build/bin/c_examples_difftest 2>&1) || fail "c_examples_difftest failed"
printf '%s\n' "$out"
has "$out" "verified_extern_difftest: 2 bindings, 0 with disagreements" ||
  fail "c_examples_difftest did not report 2 bindings with 0 disagreements"
out=$(lake env .lake/build/bin/verified_extern_c_read Examples.SipHash Examples.Fnv1a 2>&1) ||
  fail "the reader rejected the examples"
printf '%s\n' "$out"
for want in "Examples.SipHash.siphash13 as vx_siphash13: ok" "Examples.Fnv1a.fnv1a as vx_fnv1a_word: ok" \
    "verified_extern_read: 2 externs checked"; do
  has "$out" "$want" || fail "the reader did not report \`$want\`"
done

# The attribute's must-fail fixtures, elaborated alone (they are in no library).
tmp=$(mktemp -d /var/tmp/c-backend.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
expectLean() {
  f=$1; want=$2
  if out=$(TMPDIR="$tmp" lake env lean "tests/Reject/$f.lean" 2>&1); then
    fail "tests/Reject/$f.lean was accepted"; return
  fi
  if ! has "$out" "$want"; then
    fail "tests/Reject/$f.lean was rejected, but not with \`$want\`:"; printf '%s\n' "$out" >&2; return
  fi
  echo "c-backend: tests/Reject/$f.lean: rejected as expected"
}
expectLean NotLiteral "the unit \`Reject.NotLiteral.unit\` must be defined by \`include_c \"…\"\`, literally"
expectLean Lvcc "c backend: the \`lvcc\` level is milestone 8"
expectLean NotScalar "c backend: parameter 1 is \`borrowed\`; the C backend takes scalar signatures only"

# The facet's must-fail fixtures: the library's native objects, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake build CRejectFacet:static 2>&1); then
  fail "CRejectFacet built"
else
  for want in \
      "Reject.WrongType/unit.c:4:10: error: conflicting types for 'vx_reject_wrong_type'" \
      "verified_extern: the C unit of \`Reject.ExtraGlobal\` defines the global symbol \`reject_extra_helper\`, which is not one of its verified symbols" \
      "verified_extern: the C unit of \`Reject.Undefined\` does not define \`vx_reject_undefined\`"; do
    if has "$out" "$want"; then echo "c-backend: CRejectFacet: refused with \`$want\`"
    else fail "CRejectFacet failed, but not with \`$want\`"; fi
  done
  for m in WrongType ExtraGlobal Undefined; do
    has "$out" "- verified_extern_c/Reject.$m:verified_extern.o" ||
      fail "CRejectFacet: the facet of Reject.$m did not fail"
  done
  [ "$fails" -eq 0 ] || printf '%s\n' "$out" >&2
fi

if [ "$fails" -ne 0 ]; then echo "c-backend: $fails check(s) failed" >&2; exit 1; fi
echo "c-backend: ok"
