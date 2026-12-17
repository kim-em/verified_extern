#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The C backend (c/), milestone 1 at the `clang` level, on stand-ins (decision 9 a). Run in c/ after
# `lake build VerifiedExternC VerifiedExternCTools verified_extern_c_read verified_extern_c_units
# Examples Examples:static c_examples_demo c_examples_difftest`.
# - The examples: the known answers (`c_examples_demo`), the difftest with no disagreement (four
#   bindings; `Examples.Double` and `Examples.InlineInclude` are inline units, the second with a
#   quoted include next to its module), the reader as the facet runs it, on the exact artifacts, on
#   each example module and each executable root, and the library's static archive, which holds the
#   object of `Examples.Xorshift`, a module neither of their roots imports.
# - The facet's environment: `--no-build`, `LEAN_CC` and `CPATH` are refused.
# - The must-fail fixtures in c/tests/Reject: the attribute refuses a unit that `include_c` did not
#   write literally, an inline unit whose source is not a literal, a unit from another module, the
#   `lvcc` compiler, a non-scalar signature and a spec with a non-standard axiom; the
#   `verified_extern.o` facet of the fixture library `CRejectFacet` refuses a definition whose type differs from EmitC's prototype, an extra global
#   definition, a unit without the bound symbol, an `alias` attribute, an assembler label, a second
#   name at the bound symbol's address (`.set`), a data symbol, a reference to another verified
#   symbol, a global name with whitespace, a hand-written unit whose file differs or is missing, a
#   `#line` directive, a byte-order mark, the digraph `%:` (also split by a line continuation), a
#   `#warning`, `__builtin_FILE`, `__TIME__`, and a `static` constructor, and its reader refuses an
#   override in a later module (a `@[csimp]` lemma for `Examples.Fnv1a.fnv1a`) and a mismatched
#   symbol (a later `@[extern "vx_fnv1a_word"]` of another type); and a caller C flag outside the
#   allowlist (`CRejectFlags`). The image-level fixtures are scripts/c-image.sh's.
# - The must-build fixtures of `CAcceptFacet`: an attribute argument named `alias`, an inline unit
#   that includes a sibling named `unit.c`, and `__FILE__` and `__BASE_FILE__` under the unit's name.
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
has "$out" "verified_extern_difftest: 4 bindings, 0 with disagreements" ||
  fail "c_examples_difftest did not report 4 bindings with 0 disagreements"
# The reader, as the facet runs it on each module, with the exact artifacts Lake fetched for this
# build (`--setup`): the facet keeps its report, `read.txt`. Each example module, and each
# executable root with its imports (an extern entry of the root itself is checked too).
tmp=$(mktemp -d /var/tmp/c-backend.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
if ! out=$(lake build Examples:static ExamplesDemo:verified_extern.o ExamplesDifftest:verified_extern.o 2>&1); then
  fail "the facets of the examples and the executable roots failed:"; printf '%s\n' "$out" >&2
fi
report() { cat ".lake/build/verified_extern/$1/read.txt" 2>/dev/null || true; }
for spec in Examples.SipHash:siphash13:vx_siphash13 Examples.Fnv1a:fnv1a:vx_fnv1a_word \
    Examples.Xorshift:xorshift64:vx_xorshift64 Examples.Double:double:vx_double \
    Examples.InlineInclude:triple:vx_triple; do
  IFS=: read -r m d sym <<< "$spec"
  out=$(report "$m")
  if has "$out" "$m.$d as $sym: ok" && has "$out" "verified_extern_read: 1 externs checked"; then
    echo "c-backend: the reader accepts $m ($sym)"
  else
    fail "the reader did not accept $m.$d as $sym:"; printf '%s\n' "$out" >&2
  fi
done
for spec in ExamplesDemo:2 ExamplesDifftest:4; do
  root=${spec%:*}; n=${spec#*:}
  out=$(report "$root")
  if has "$out" "verified_extern_read: $n externs checked"; then
    echo "c-backend: the reader accepts $root ($n externs)"
  else
    fail "the reader on $root did not check $n externs:"; printf '%s\n' "$out" >&2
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
elif has "$out" "verified_extern: \`LEAN_CC\` is set (\`/bin/false\`); it changes which C compiler runs or what it does"; then
  echo "c-backend: LEAN_CC: refused as expected"
else
  fail "with LEAN_CC set, the facet failed, but not with the expected message:"; printf '%s\n' "$out" >&2
fi

# A compiler-affecting variable refuses the build: Lake compiles the Lean-generated callers with the
# inherited environment (the facet's own clang runs in a cleared one besides).
mkdir "$tmp/cpath"
printf '#error "CPATH reached the compiler"\n' > "$tmp/cpath/stdint.h"
if out=$(CPATH="$tmp/cpath" LAKE_ARTIFACT_CACHE=false lake build Examples.Fnv1a:verified_extern.o 2>&1); then
  fail "the facet built with CPATH set"
elif has "$out" "verified_extern: \`CPATH\` is set (\`$tmp/cpath\`); it changes which C compiler runs or what it does"; then
  echo "c-backend: CPATH: refused as expected"
else
  fail "with CPATH set, the facet failed, but not with the expected message:"; printf '%s\n' "$out" >&2
fi

# A caller C flag outside the allowlist refuses the build (the library `CRejectFlags`; the facet
# checks every target of the workspace, this fixture only from its own modules).
if out=$(LAKE_ARTIFACT_CACHE=false lake build Flags.Fine:verified_extern.o 2>&1); then
  fail "the facet built with a caller flag outside the allowlist"
elif has "$out" "verified_extern: the C compiler option \`-DVX_REJECT_FLAG\` is not allowed (library \`CRejectFlags\` has it in \`moreLeancArgs\`"; then
  echo "c-backend: moreLeancArgs: refused as expected"
else
  fail "with a caller flag outside the allowlist, the facet failed, but not with the expected message:"
  printf '%s\n' "$out" >&2
fi

# The attribute's must-fail fixtures, elaborated alone (they are in no library), by `lake lean`,
# which passes the exact artifacts of their imports.
expectLean() {
  f=$1; want=$2
  if out=$(TMPDIR="$tmp" lake lean "tests/Reject/$f.lean" 2>&1); then
    fail "tests/Reject/$f.lean was accepted"; return
  fi
  if ! has "$out" "$want"; then
    fail "tests/Reject/$f.lean was rejected, but not with \`$want\`:"; printf '%s\n' "$out" >&2; return
  fi
  echo "c-backend: tests/Reject/$f.lean: rejected as expected"
}
expectLean NotLiteral "the unit \`Reject.NotLiteral.unit\` must be defined by \`include_c \"…\"\` or \`inline_c \"…\"\`, literally"
expectLean InlineNotLiteral "the unit \`Reject.InlineNotLiteral.unit\` must be defined by \`include_c \"…\"\` or \`inline_c \"…\"\`, literally"
expectLean CrossModule "c backend: the unit \`Examples.Fnv1a.unit\` is declared in another module; milestone 1's units must be declared in the binding's own module"
expectLean Lvcc "c backend: the \`lvcc\` level is milestone 8"
expectLean NotScalar "c backend: parameter 1 is \`borrowed\`; the C backend takes scalar signatures only"
expectLean Axiom "verified_extern: \`Reject.Axiom.double.spec\` depends on [Reject.Axiom.trustMe]; only \`propext\`, \`Classical.choice\` and \`Quot.sound\` are allowed"

# The facet's must-fail fixtures: the library's native objects, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake build CRejectFacet:static 2>&1); then
  fail "CRejectFacet built"
else
  for want in \
      "<stdin>:4:10: error: conflicting types for 'vx_reject_wrong_type'" \
      "verified_extern: the C unit of \`Reject.ExtraGlobal\` defines the global symbol \`reject_extra_helper\`, which is not one of its verified symbols" \
      "verified_extern: the C unit of \`Reject.Undefined\` does not define \`vx_reject_undefined\`" \
      "verified_extern: the C unit \`Reject.SecondName.unit\` of \`Reject.SecondName\` uses the attribute \`alias\`" \
      "verified_extern: the C unit \`Reject.AsmLabel.unit\` of \`Reject.AsmLabel\` uses \`__asm__\`" \
      "verified_extern: the C unit \`Reject.LineMarker.unit\` of \`Reject.LineMarker\` uses the directive \`#line\`" \
      "verified_extern: the C unit \`Reject.BomLine.unit\` of \`Reject.BomLine\` uses the character U+feff, outside printable ASCII" \
      "verified_extern: the C unit \`Reject.DigraphLine.unit\` of \`Reject.DigraphLine\` uses the digraph \`%:\`" \
      "<stdin>:3:2: error: \"reject: a preprocessor warning\" [-Werror,-W#warnings]" \
      "verified_extern: the C unit \`Reject.SplitDigraph.unit\` of \`Reject.SplitDigraph\` uses the digraph \`%:\`" \
      "verified_extern: the C unit \`Reject.BuiltinFile.unit\` of \`Reject.BuiltinFile\` uses the source-location builtin \`__builtin_FILE\`" \
      "error: expansion of date or time macro is not reproducible [-Werror,-Wdate-time]" \
      "verified_extern: the C unit of \`Reject.Constructor\` has the section \`.init_array\`, whose entries run at startup or shutdown" \
      "verified_extern: the C unit of \`Reject.SetAlias\` has the symbol \`reject_second_name\` at the address of \`vx_reject_set_alias\`; a verified symbol may have no second name" \
      "verified_extern: the C unit of \`Reject.Data\` defines \`vx_reject_data\` as a \`OBJECT\` symbol; a verified symbol must be a function (\`FUNC\`)" \
      "verified_extern: the C unit of \`Reject.CallsVerified\` refers to \`vx_fnv1a_word\`, in the verified prefix \`vx_\`" \
      "verified_extern: the C unit of \`Reject.Whitespace\` has the global or undefined symbol \`reject helper\`, which is not a C identifier" \
      "verified_extern: the C unit \`Reject.Stale.unit\` of \`Reject.Stale\` differs from its file" \
      "verified_extern: the C unit \`Reject.Missing.unit\` of \`Reject.Missing\` records the file \`missing.c\`, but" \
      "verified_extern_read: Examples.Fnv1a: \`Examples.Fnv1a.fnv1a\` is replaced by the \`@[csimp]\` lemma \`Reject.Override.fnv1a_eq_other\`" \
      "verified_extern_read: Reject.OtherExtern: \`Reject.OtherExtern.fake\` has the extern entry \`vx_fnv1a_word\`, in a verified prefix, but is not a checked verified binding" \
      ; do
    if has "$out" "$want"; then echo "c-backend: CRejectFacet: refused with \`$want\`"
    else fail "CRejectFacet failed, but not with \`$want\`"; fi
  done
  for m in WrongType ExtraGlobal Undefined SecondName AsmLabel SetAlias Data CallsVerified Whitespace Stale Missing LineMarker Constructor BomLine DigraphLine Warning SplitDigraph BuiltinFile Time Override OtherExtern; do
    has "$out" "- verified_extern_c/Reject.$m:verified_extern.o" ||
      fail "CRejectFacet: the facet of Reject.$m did not fail"
  done
  [ "$fails" -eq 0 ] || printf '%s\n' "$out" >&2
fi

# The facet's must-build fixtures, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake build CAcceptFacet:static 2>&1); then
  syms=$(nm -A .lake/build/lib/libverified__extern__c_CAcceptFacet.a)
  for s in vx_accept_attr_args vx_accept_sibling_unit vx_accept_file_name; do
    if printf '%s\n' "$syms" | grep -E " T $s\$" >/dev/null; then echo "c-backend: CAcceptFacet: $s built"
    else fail "CAcceptFacet does not define $s"; fi
  done
else
  fail "CAcceptFacet failed:"; printf '%s\n' "$out" >&2
fi

if [ "$fails" -ne 0 ]; then echo "c-backend: $fails check(s) failed" >&2; exit 1; fi
echo "c-backend: ok"
