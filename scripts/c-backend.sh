#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The C backend (c/), milestone 1 at the `clang` level and milestone 1b's `lvcc` compiler
# (object-built), on stand-ins (decision 9 a). Run in c/ after `scripts/lean-cc-pin.sh` and
# `lake build VerifiedExternC VerifiedExternCTools verified_extern_c_read verified_extern_c_units
# Examples Examples:static c_examples_demo c_examples_difftest`.
# - The pinned lean-cc is installed (`scripts/lean-cc-pin.sh --check`).
# - The examples: the known answers (`c_examples_demo`), the difftest with no disagreement (six
#   bindings in one image, four compiled by clang and two by lean-cc: `Examples.Double` and
#   `Examples.InlineInclude` are inline units, the second with a quoted include next to its module;
#   `Examples.Mix` and `Examples.Rotl` are `lvcc` units, a file with a quoted include and an inline
#   unit), the reader as the facet runs it, on the exact artifacts, on each example module and each
#   executable root, and the library's static archive, which holds the object of
#   `Examples.Xorshift`, a module neither of their roots imports.
# - The `lvcc` units: the facet's record names `lvcc`, the pin and the AST record, which the pinned
#   lean-cc accepts for the object again; the reader's `--min-level lvcc` accepts an `lvcc` module
#   and refuses a `clang` one.
# - The facet's environment: `--no-build`, `LEAN_CC` and `CPATH` are refused.
# - The must-fail fixtures in c/tests/Reject: the attribute refuses a unit that `include_c` did not
#   write literally, an inline unit whose source is not a literal, a unit from another module, a
#   non-scalar signature and a spec with a non-standard axiom; the
#   `verified_extern.o` facet of the fixture library `CRejectFacet` refuses a definition whose type differs from EmitC's prototype, an extra global
#   definition, a unit without the bound symbol, an `alias` attribute, an assembler label, a second
#   name at the bound symbol's address (`.set`), a data symbol, a reference to another verified
#   symbol, a global name with whitespace, a hand-written unit whose file differs or is missing, a
#   `#line` directive, a byte-order mark, the digraph `%:` (also split by a line continuation), a
#   `#warning`, `__builtin_FILE`, `__TIME__`, and a `static` constructor, and its reader refuses an
#   override in a later module (a `@[csimp]` lemma for `Examples.Fnv1a.fnv1a`) and a mismatched
#   symbol (a later `@[extern "vx_fnv1a_word"]` of another type); and a caller C flag outside the
#   allowlist (`CRejectFlags`). The image-level fixtures are scripts/c-image.sh's.
# - The `lvcc` must-fail fixtures: the facet of `CRejectLvcc` refuses a unit outside lean-cc's slices
#   (a thread-local object, with lean-cc's error naming it), a unit that includes `lean.h`, and a
#   unit whose bindings select two compilers, a snapshot naming an identifier lean-cc could
#   predefine (`__PIE__`), and one calling `__builtin_constant_p`; an `lvcc` unit in a link that
#   exports its symbols is refused: an executable with `supportInterpreter` (Lake's `-rdynamic`),
#   one whose own `moreLinkArgs` give `-rdynamic`, a library's shared library (`:shared`) and a
#   module's (`:dynlib`); the symbol audit's lean-cc text anchor is exactly the record's (another
#   tag, another offset, a second copy, a global one, another name at the function's address:
#   edited copies of `Examples.Mix`'s object); a wrong pin (an installation whose `pin.json` gives
#   another digest, or another commit) is refused before lean-cc runs.
# - Stable identity: building the facets again gives the same records (`unit.json`), at the same
#   published paths, with the same object, AST record and proof identity.
# - The must-build fixtures of `CAcceptFacet`: an attribute argument named `alias`, an inline unit
#   that includes a sibling named `unit.c`, `__FILE__` and `__BASE_FILE__` under the unit's name, and
#   an `lvcc` unit whose conditionals clang and lean-cc's own preprocessing decide differently
#   (`Accept.LvccView`: lean-cc compiles clang's branch), and an `lvcc` unit in the file
#   `@lvcc_at.c` calling allowed builtins (`Accept.LvccAt`).
# Exit status: 0 if every check passes, 1 otherwise.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root/c"
fails=0
fail() { echo "c-backend: $*" >&2; fails=$((fails + 1)); }
has() { printf '%s\n' "$1" | grep -F -- "$2" >/dev/null; }

# The pinned lean-cc.
"$root/scripts/lean-cc-pin.sh" --check || fail "the pinned lean-cc is not installed (scripts/lean-cc-pin.sh)"
lccdir=".lake/lean-cc/$(tr -d '[:space:]' < lean-cc-rev)"

# The examples.
if out=$(.lake/build/bin/c_examples_demo 2>&1); then echo "c-backend: c_examples_demo: $out"
else fail "c_examples_demo failed:"; printf '%s\n' "$out" >&2; fi
out=$(.lake/build/bin/c_examples_difftest 2>&1) || fail "c_examples_difftest failed"
printf '%s\n' "$out"
has "$out" "verified_extern_difftest: 6 bindings, 0 with disagreements" ||
  fail "c_examples_difftest did not report 6 bindings with 0 disagreements"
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
    Examples.InlineInclude:triple:vx_triple Examples.Mix:mix:vx_mix Examples.Rotl:rotl:vx_rotl; do
  IFS=: read -r m d sym <<< "$spec"
  out=$(report "$m")
  if has "$out" "$m.$d as $sym: ok" && has "$out" "verified_extern_read: 1 externs checked"; then
    echo "c-backend: the reader accepts $m ($sym)"
  else
    fail "the reader did not accept $m.$d as $sym:"; printf '%s\n' "$out" >&2
  fi
done
for spec in ExamplesDemo:2 ExamplesDifftest:6; do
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

# The `lvcc` units: compiled by the pinned lean-cc, with an AST record that it accepts for the object
# again; and the reader's minimum level.
for spec in Examples.Mix:lvcc Examples.Rotl:lvcc Examples.Fnv1a:clang Examples.Double:clang; do
  m=${spec%:*}; want=${spec#*:}
  u=".lake/build/verified_extern/$m/unit.json"
  got=$(jq -r .compiler "$u" 2>/dev/null || true)
  if [ "$got" = "$want" ]; then echo "c-backend: $m is compiled by $want"
  else fail "$m: the facet's record names the compiler \`$got\`, not \`$want\`"; continue; fi
  [ "$want" = lvcc ] || continue
  rec=$(jq -r .lvcc.record "$u"); obj=$(jq -r .object "$u")
  if [ "$(jq -r .lvcc.leanCc.sha256 "$u")" = "$(jq -r .sha256 "$lccdir/pin.json")" ] &&
      [ "$(jq -r .lvcc.recordSha256 "$u")" = "$(sha256sum "$rec" | cut -d' ' -f1)" ] &&
      out=$(env -i LC_ALL=C PATH=/usr/bin:/bin XDG_CACHE_HOME="$tmp/xdg" "$lccdir/lean-cc" \
        "--check-ast-record=$rec" "$obj" 2>&1) &&
      has "$out" "(unit SHA-256 $(jq -r .lvcc.unitSha256 "$u"))"; then
    echo "c-backend: $m: the pinned lean-cc accepts its AST record"
  else
    fail "$m: its AST record is not the pinned lean-cc's, or lean-cc refuses it:"; printf '%s\n' "$out" >&2
  fi
done
# The bounds of the symbol audit's exception for lean-cc's text anchor, on edited copies of
# `Examples.Mix`'s object (`verified_extern_object_audit`, the facet's audit): the object itself
# passes; another tag, the anchor at another offset, a second copy, a global anchor, and another
# local name at `vx_mix`'s address are refused.
u=.lake/build/verified_extern/Examples.Mix/unit.json
o=$(jq -r .object "$u")
anchor=$(nm "$o" | awk '$3 ~ /^__vcc_text\./ {print $3}')
audit() { lake script run verified_extern_object_audit "$u" "$1" 2>&1; }
if [ -n "$anchor" ] && out=$(audit "$o") && has "$out" "verified_extern_object_audit: ok"; then
  echo "c-backend: the symbol audit accepts Examples.Mix's object with its anchor \`$anchor\`"
else fail "the symbol audit refused Examples.Mix's own object:"; printf '%s\n' "$out" >&2; fi
for spec in "tag:--redefine-sym $anchor=__vcc_text.Lvwrong" \
    "offset:--strip-symbol $anchor --add-symbol $anchor=.text:4,local" \
    "duplicate:--add-symbol $anchor=.text:0,local" "global:--globalize-symbol $anchor" \
    "alias:--add-symbol vx_mix_alias=.text:0,local"; do
  k=${spec%%:*}
  # shellcheck disable=SC2086
  objcopy ${spec#*:} "$o" "$tmp/anchor-$k.o"
  case "$k" in
    alias) want="has the symbol \`vx_mix_alias\` at the address of \`vx_mix\`" ;;
    *) want="the C unit of \`Examples.Mix\` has the text labels" ;;
  esac
  if out=$(audit "$tmp/anchor-$k.o"); then fail "the symbol audit accepted an lvcc object with an edited anchor ($k)"
  elif has "$out" "$want"; then echo "c-backend: the symbol audit refuses an lvcc object's anchor edited ($k)"
  else fail "the symbol audit refused an edited anchor ($k), but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
done
# Stable identity: the facets again, on unchanged inputs, give the same records at the same paths
# (and so the same objects, AST records and proof identities, whose digests the records hold).
for m in Examples.Mix Examples.Rotl Examples.Fnv1a; do
  cp ".lake/build/verified_extern/$m/unit.json" "$tmp/stable-$m.json"
done
# (`Examples:static`, as the first build: with the artifact cache off, a build of one module of
# `Examples` alone leaves it out of date for the library's archive, which `--no-build` below reads.)
lake build Examples:static >/dev/null 2>&1 || fail "the facets of Examples failed on the second build"
for m in Examples.Mix Examples.Rotl Examples.Fnv1a; do
  u2=".lake/build/verified_extern/$m/unit.json"
  if cmp -s "$tmp/stable-$m.json" "$u2" && [ "$(jq -r .sha256 "$u2")" = "$(sha256sum "$(jq -r .object "$u2")" | cut -d' ' -f1)" ] &&
      { [ "$(jq -r .compiler "$u2")" = clang ] ||
        [ "$(jq -r .lvcc.recordSha256 "$u2")" = "$(sha256sum "$(jq -r .lvcc.record "$u2")" | cut -d' ' -f1)" ]; }; then
    echo "c-backend: $m: a second build gives the same record, object and AST record"
  else fail "$m: a second build on the same inputs gave another record or object"; fi
done

R=.lake/build/bin/verified_extern_c_read
setup() { echo ".lake/build/verified_extern/$1/setup.json"; }
if out=$("$R" --min-level lvcc --setup "$(setup Examples.Mix)" Examples.Mix 2>&1) &&
    has "$out" "Examples.Mix.mix as vx_mix: ok"; then
  echo "c-backend: --min-level lvcc accepts Examples.Mix"
else fail "--min-level lvcc refused Examples.Mix:"; printf '%s\n' "$out" >&2; fi
want="\`Examples.Fnv1a.fnv1a\` was built with the compiler \`clang\`, below the required level \`lvcc\`"
if out=$("$R" --min-level lvcc --setup "$(setup Examples.Fnv1a)" Examples.Fnv1a 2>&1); then
  fail "--min-level lvcc accepted Examples.Fnv1a"
elif has "$out" "$want"; then echo "c-backend: --min-level lvcc refuses Examples.Fnv1a"
else fail "--min-level lvcc refused Examples.Fnv1a, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi

# `--no-build`: the facet is never up to date, and fails before touching its outputs.
o=.lake/build/verified_extern/Examples.Fnv1a/unit.json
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

# The `lvcc` must-fail fixtures, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake build CRejectLvcc:static 2>&1); then
  fail "CRejectLvcc built"
else
  for want in \
      "verified_extern: lean-cc did not compile the C unit \`RejectLvcc.ThreadLocal.unit\` of \`RejectLvcc.ThreadLocal\` (the \`lvcc\` compiler takes units inside lean-cc's current language slices only)" \
      "<stdin>:4:31: error: the global 'last' is thread-local; thread-local storage is a later slice [slice.global]" \
      "verified_extern: the C unit \`RejectLvcc.LeanHeader.unit\` of \`RejectLvcc.LeanHeader\` uses, after clang's preprocessing, the directive \`#pragma clang diagnostic push\`" \
      "verified_extern: the C unit \`RejectLvcc.Reserved.unit\` of \`RejectLvcc.Reserved\` uses, after clang's preprocessing, the identifier \`__PIE__\`, which \`lean-cc\`'s preprocessor may define as a macro" \
      "verified_extern: \`RejectLvcc.Mixed\` binds symbols of its C unit with the compilers [clang, lvcc]" \
      "verified_extern: the C unit \`RejectLvcc.ConstantP.unit\` of \`RejectLvcc.ConstantP\` uses, after clang's preprocessing, the builtin \`__builtin_constant_p\`, which clang and lean-cc are not known to evaluate alike" \
      ; do
    if has "$out" "$want"; then echo "c-backend: CRejectLvcc: refused with \`$want\`"
    else fail "CRejectLvcc failed, but not with \`$want\`"; fi
  done
  for m in ThreadLocal LeanHeader Mixed Reserved ConstantP; do
    has "$out" "- verified_extern_c/RejectLvcc.$m:verified_extern.o" ||
      fail "CRejectLvcc: the facet of RejectLvcc.$m did not fail"
  done
fi

# An `lvcc` binding in a link with exported symbols (`supportInterpreter`: Lake's `-rdynamic`):
# refused before the linker runs. A throwaway build.
want="verified_extern: the link of \`Flags.LvccInterp\` exports its symbols (an executable with \`supportInterpreter\`, which Lake links with \`-rdynamic\`, or a shared library), but \`Examples.Mix.mix\` (\`vx_mix\`, in \`Examples.Mix\`) is an \`lvcc\` binding"
if out=$(LAKE_ARTIFACT_CACHE=false lake build c_reject_lvcc_interp 2>&1); then
  fail "c_reject_lvcc_interp linked"
elif has "$out" "$want"; then echo "c-backend: an lvcc binding in a link with exported symbols: refused"
else fail "c_reject_lvcc_interp failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
# The other links that export an `lvcc` unit's symbols, refused by the `verified_extern.o` facet for
# the fetch that links it: an executable's own `-rdynamic`, a library's shared library and a
# module's. The library itself builds. Throwaway builds.
exported="which cannot give its verified symbols hidden visibility, but it is linked into"
for spec in "c_reject_lvcc_rdynamic|Examples.Mix|the link of \`Flags.LvccRdynamic\`, whose link argument \`-rdynamic\` exports its symbols" \
    "CRejectLvccShared:shared|Shared.LvccLib|the shared library of \`CRejectLvccShared\` (\`CRejectLvccShared:shared\`)" \
    "Shared.LvccLib:dynlib|Shared.LvccLib|the shared library of the module \`Shared.LvccLib\` (\`Shared.LvccLib:dynlib\`"; do
  IFS='|' read -r t m what <<< "$spec"
  want="verified_extern: the unit of \`$m\` is compiled by lean-cc (\`lvcc\`), $exported $what"
  if out=$(LAKE_ARTIFACT_CACHE=false lake build "$t" 2>&1); then fail "$t built"
  elif has "$out" "$want"; then echo "c-backend: $t: an lvcc unit in a link with exported symbols: refused"
  else fail "$t failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
done
if out=$(LAKE_ARTIFACT_CACHE=false lake build CRejectLvccShared 2>&1); then
  echo "c-backend: CRejectLvccShared builds as a library"
else fail "CRejectLvccShared does not build as a library:"; printf '%s\n' "$out" >&2; fi

# A wrong pin: the installation's `pin.json` gives another digest, or another commit (edited in
# place, and restored on exit). The facet refuses before lean-cc runs. A throwaway build.
pin="$lccdir/pin.json"
cp "$pin" "$tmp/pin.json"
trap 'cp "$tmp/pin.json" "$pin"; rm -rf "$tmp"' EXIT
for spec in "sha256:has the SHA-256 $(jq -r .sha256 "$tmp/pin.json"), not the $(printf '0%.0s' $(seq 64)) that" \
    "rev:names the commit \`$(printf 'f%.0s' $(seq 40))\`, not"; do
  k=${spec%%:*}; want=${spec#*:}
  case "$k" in
    sha256) jq --arg v "$(printf '0%.0s' $(seq 64))" '.sha256 = $v' "$tmp/pin.json" > "$pin" ;;
    rev) jq --arg v "$(printf 'f%.0s' $(seq 40))" '.rev = $v' "$tmp/pin.json" > "$pin" ;;
  esac
  if out=$(LAKE_ARTIFACT_CACHE=false lake build Examples.Mix:verified_extern.o 2>&1); then
    fail "the facet built an lvcc unit with a pin.json of another $k"
  elif has "$out" "verified_extern: \`Examples.Mix\` selects the \`lvcc\` compiler, but" && has "$out" "$want"; then
    echo "c-backend: a pin of another $k: refused"
  else
    fail "with a pin of another $k, the facet failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2
  fi
  cp "$tmp/pin.json" "$pin"
done
# The real pin again, for the outputs the later scripts read.
lake build Examples.Mix:verified_extern.o >/dev/null 2>&1 || fail "Examples.Mix does not build with the restored pin"

# The facet's must-build fixtures, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake build CAcceptFacet:static 2>&1); then
  syms=$(nm -A .lake/build/lib/libverified__extern__c_CAcceptFacet.a)
  for s in vx_accept_attr_args vx_accept_sibling_unit vx_accept_file_name vx_accept_lvcc_view \
      vx_accept_lvcc_at; do
    if printf '%s\n' "$syms" | grep -E " T $s\$" >/dev/null; then echo "c-backend: CAcceptFacet: $s built"
    else fail "CAcceptFacet does not define $s"; fi
  done
else
  fail "CAcceptFacet failed:"; printf '%s\n' "$out" >&2
fi

if [ "$fails" -ne 0 ]; then echo "c-backend: $fails check(s) failed" >&2; exit 1; fi
echo "c-backend: ok"
