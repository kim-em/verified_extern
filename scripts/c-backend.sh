#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The C backend (c/), milestone 1 at the `clang` level, on stand-ins (decision 9 a). Run in c/ after
# `lake build VerifiedExternC VerifiedExternCTools verified_extern_c_read verified_extern_c_units
# Examples Examples:static c_examples_demo c_examples_difftest`.
# - The examples: the known answers (`c_examples_demo`), the difftest with no disagreement (three
#   bindings, one of them an inline unit, `Examples.Double`), the reader on the four bindings and on
#   each executable root, and the library's static archive,
#   which holds the object of `Examples.Xorshift`, a module neither root imports.
# - The facet's own refusals: `--no-build` (a build is required) and `LEAN_CC` set.
# - The must-fail fixtures in c/tests/Reject: the attribute refuses a unit that `include_c` did not
#   write literally, an inline unit whose source is not a literal, the `lvcc` compiler and a
#   non-scalar signature; the `verified_extern.o` facet
#   of the fixture library `CRejectFacet` refuses a definition whose type differs from EmitC's
#   prototype, an extra global definition, a unit without the bound symbol, an alias in the source
#   (`__attribute__((alias))`), a second name at the bound symbol's address (`.set`), a data symbol,
#   a reference to another verified symbol, a global name with whitespace, and a frozen literal
#   whose file differs or is missing.
# Exit status: 0 if every check passes, 1 otherwise.
set -euo pipefail
cd "$(dirname "$0")/../c"
fails=0
fail() { echo "c-backend: $*" >&2; fails=$((fails + 1)); }
has() { printf '%s\n' "$1" | grep -F -- "$2" >/dev/null; }

# The examples.
if out=$(.lake/build/bin/c_examples_demo 2>&1); then echo "c-backend: c_examples_demo: $out"
else fail "c_examples_demo failed:"; printf '%s\n' "$out" >&2; fi
out=$(.lake/build/bin/c_examples_difftest 2>&1) || fail "c_examples_difftest failed"
printf '%s\n' "$out"
has "$out" "verified_extern_difftest: 3 bindings, 0 with disagreements" ||
  fail "c_examples_difftest did not report 3 bindings with 0 disagreements"
creader() { lake env .lake/build/bin/verified_extern_c_read "$@" 2>&1; }
out=$(creader Examples.SipHash Examples.Fnv1a Examples.Xorshift Examples.Double) || fail "the reader rejected the examples"
printf '%s\n' "$out"
for want in "Examples.SipHash.siphash13 as vx_siphash13: ok" "Examples.Fnv1a.fnv1a as vx_fnv1a_word: ok" \
    "Examples.Xorshift.xorshift64 as vx_xorshift64: ok" "Examples.Double.double as vx_double: ok" \
    "verified_extern_read: 4 externs checked"; do
  has "$out" "$want" || fail "the reader did not report \`$want\`"
done
# Each executable root, with its imports: an extern entry of the root itself is checked too.
for spec in ExamplesDemo:2 ExamplesDifftest:3; do
  root=${spec%:*}; n=${spec#*:}
  if out=$(creader "$root"); then
    has "$out" "verified_extern_read: $n externs checked" ||
      fail "the reader on $root did not check $n externs:"$'\n'"$out"
    echo "c-backend: the reader accepts $root"
  else
    fail "the reader rejected $root:"; printf '%s\n' "$out" >&2
  fi
done
# The static archive holds every module's object, including that of a module neither root imports.
syms=$(nm -A .lake/build/lib/libverified__extern__c_Examples.a)
if printf '%s\n' "$syms" | grep -E ' T vx_xorshift64$' >/dev/null; then
  echo "c-backend: Examples:static holds the object of Examples.Xorshift"
else
  fail "Examples:static does not define vx_xorshift64"
fi

# `--no-build`: the facet is never up to date, and fails before touching its outputs.
o=.lake/build/verified_extern/Examples.Fnv1a/verified_extern.o
before=$(stat -c %Y.%i "$o")
rc=0; out=$(lake build --no-build Examples:static 2>&1) || rc=$?
if [ "$rc" -eq 3 ] && has "$out" "verified_extern: the \`verified_extern.o\` facet of \`Examples.Fnv1a\` runs on every build and is never up to date; a build is required"; then
  echo "c-backend: --no-build: refused as expected"
else
  fail "--no-build did not fail with exit status 3 and the facet's message (status $rc):"
  printf '%s\n' "$out" >&2
fi
[ "$(stat -c %Y.%i "$o")" = "$before" ] || fail "--no-build changed $o"

# `LEAN_CC`: the facet refuses before building anything (`/bin/false` would fail any compile).
if out=$(LEAN_CC=/bin/false LAKE_ARTIFACT_CACHE=false lake build Examples.Fnv1a:verified_extern.o 2>&1); then
  fail "the facet built with LEAN_CC set"
elif has "$out" "verified_extern: \`LEAN_CC\` is set (\`/bin/false\`); the \`clang\` level compiles with the Lean toolchain's own clang only"; then
  echo "c-backend: LEAN_CC: refused as expected"
else
  fail "with LEAN_CC set, the facet failed, but not with the expected message:"; printf '%s\n' "$out" >&2
fi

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
expectLean NotLiteral "the unit \`Reject.NotLiteral.unit\` must be defined by \`include_c \"…\"\` or \`inline_c \"…\"\`, literally"
expectLean InlineNotLiteral "the unit \`Reject.InlineNotLiteral.unit\` must be defined by \`include_c \"…\"\` or \`inline_c \"…\"\`, literally"
expectLean Lvcc "c backend: the \`lvcc\` level is milestone 8"
expectLean NotScalar "c backend: parameter 1 is \`borrowed\`; the C backend takes scalar signatures only"

# The facet's must-fail fixtures: the library's native objects, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake build CRejectFacet:static 2>&1); then
  fail "CRejectFacet built"
else
  for want in \
      "src/unit.c:4:10: error: conflicting types for 'vx_reject_wrong_type'" \
      "verified_extern: the C unit of \`Reject.ExtraGlobal\` defines the global symbol \`reject_extra_helper\`, which is not one of its verified symbols" \
      "verified_extern: the C unit of \`Reject.Undefined\` does not define \`vx_reject_undefined\`" \
      "verified_extern: the C unit \`Reject.Alias.unit\` of \`Reject.Alias\` contains \`alias\`; a unit may not alias or rename symbols" \
      "verified_extern: the C unit of \`Reject.SetAlias\` has the symbol \`reject_second_name\` at the address of \`vx_reject_set_alias\` (an alias)" \
      "verified_extern: the C unit of \`Reject.Data\` defines \`vx_reject_data\` as a \`OBJECT\` symbol; a verified symbol must be a function (\`FUNC\`)" \
      "verified_extern: the C unit of \`Reject.CallsVerified\` refers to \`vx_fnv1a_word\`, in the verified prefix \`vx_\`" \
      "verified_extern: the object of \`Reject.Whitespace\` has a malformed symbol table line (a name with whitespace?)" \
      "verified_extern: the frozen unit \`Reject.Stale.unit\` of \`Reject.Stale\` differs from its file" \
      "verified_extern: the frozen unit \`Reject.Missing.unit\` of \`Reject.Missing\` records the file \`missing.c\`, but" \
      ; do
    if has "$out" "$want"; then echo "c-backend: CRejectFacet: refused with \`$want\`"
    else fail "CRejectFacet failed, but not with \`$want\`"; fi
  done
  for m in WrongType ExtraGlobal Undefined Alias SetAlias Data CallsVerified Whitespace Stale Missing; do
    has "$out" "- verified_extern_c/Reject.$m:verified_extern.o" ||
      fail "CRejectFacet: the facet of Reject.$m did not fail"
  done
  [ "$fails" -eq 0 ] || printf '%s\n' "$out" >&2
fi

if [ "$fails" -ne 0 ]; then echo "c-backend: $fails check(s) failed" >&2; exit 1; fi
echo "c-backend: ok"
