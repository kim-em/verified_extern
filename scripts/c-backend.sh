#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The C backend (c/), milestone 1 at the `clang` level and milestone 1b's `lvcc` compiler
# (object-built), on lean-c-frontend's `include_c` and `inline_c` and the stand-in for
# lean-ffi-proofs' `LeanCImplements` (decision 9 a). Run in c/ after `scripts/lean-cc-pin.sh` and
# `lake build VerifiedExternC VerifiedExternCTools verified_extern_c_read verified_extern_c_units
# Examples ExamplesLvcc Examples:static c_examples_demo c_examples_difftest`.
# - The pinned lean-cc is installed (`scripts/lean-cc-pin.sh --check`).
# - The examples: the known answers (`c_examples_demo`), the difftest with no disagreement (six
#   bindings in one image, four compiled by clang and two by lean-cc: `Examples.Double` and
#   `Examples.InlineInclude` are inline units, the second with a quoted include next to its module;
#   `Examples.Mix` and `Examples.Rotl` are `lvcc` units, a file with a quoted include and an inline
#   unit, in `ExamplesLvcc`), the reader as the facet runs it, on the exact artifacts, on each
#   example module and each executable root, and the static archive of `Examples` (the clang
#   examples), which holds the object of `Examples.Xorshift`, a module neither of their roots
#   imports.
# - The `lvcc` units: the facet's record names `lvcc`, the pin and the AST record, which the pinned
#   lean-cc accepts for the object again; the reader's `--min-level lvcc` accepts an `lvcc` module
#   and refuses a `clang` one.
# - The facet's environment: `--no-build`, `LEAN_CC` and `CPATH` are refused.
# - The must-fail fixtures in c/tests/Reject: the attribute refuses a unit that `include_c` did not
#   write literally, an inline unit that is another constant, a unit from another module, a
#   non-scalar signature, a spec with a non-standard axiom, and statements not of the shape
#   `LeanCImplements units sym (LeanFnSpec.of sig f)`: another head (a definition unfolding to
#   `LeanCImplements`), a spec that is not literally `LeanFnSpec.of sig f`, a signature that is not
#   a literal, an `f` that is not the declaration, and a signature that is not the declaration's
#   type (also a structure wrapping the scalar, `Reject.StructWrapper`), and (the decoder alone,
#   `Reject.FromArity`, `Reject.ImplementsArity`) `LeanCImplementsFrom` and `LeanCImplements` at
#   the wrong arity; the
#   `verified_extern.o` facet of the fixture library `CRejectFacet` refuses a definition whose type differs from EmitC's prototype, an extra global
#   definition, a unit without the bound symbol, an `alias` attribute, an assembler label (spelled
#   `__asm__`, and `asm`, a keyword in the pinned GNU dialect), a second
#   name at the bound symbol's address (`.set`), a data symbol, a reference to another verified
#   symbol, a global name with whitespace, a manifest whose dialect is not `gnu17`, a
#   `#line` directive, the digraph `%:` (also split by a line continuation), a
#   `#warning` (a warning of the frontend's, refused also in a system root's header, where clang
#   keeps quiet), an enumerator outside `int` (an elaboration warning of the frontend's), a
#   `#line` in a system root's header split by a backslash, a space and a newline (which clang
#   splices), after a NUL byte (whitespace to clang) or after a header name with an apostrophe,
#   a user root's header that a system header's macro makes a system header (the line markers'
#   flag `3` on a user file), a system root's header whose query clang
#   answers otherwise changes only the files read (the dependency check), and `__TIME__`, a manifest whose predefined-macro set (lean-c-frontend#279) is not
#   clang's under the facet's flags (`Reject.PredefModule`, and `Reject.ExplicitUndef`, a name the
#   set undefines that clang's features header defines), and its reader refuses an
#   override in a later module (a `@[csimp]` lemma for `Examples.Fnv1a.fnv1a`) and a mismatched
#   symbol (a later `@[extern "vx_fnv1a_word"]` of another type); and a caller C flag outside the
#   allowlist (`CRejectFlags`). lean-c-frontend refuses to elaborate (`lean-cfront-embed update`
#   writes no record for) a byte-order mark, `__builtin_FILE` and a `static` constructor, which the
#   facet's scans refused when the units were stand-ins. The image-level fixtures are
#   scripts/c-image.sh's.
# - The `lvcc` must-fail fixtures: the facet of each module of `CRejectLvcc` refuses a unit outside
#   lean-cc's slices (a thread-local object, with lean-cc's error naming it), a unit whose bindings select two compilers, a snapshot naming an identifier lean-cc
#   could predefine (`__PIE__`, and `linux` after undefining clang's macro), one calling `__builtin_constant_p`, one defining its own
#   `__builtin_popcount`, one with a label of that name, and one with an unused local (which only
#   the clang gate refuses). An `lvcc` unit is refused when it is fetched other than for Lake's own
#   link of an executable without exported symbols: an executable with `supportInterpreter` (Lake's
#   `-rdynamic`), one whose own `moreLinkArgs` give `-rdynamic` or a clang configuration file, one
#   that links a shared library (`moreLinkLibs`), a custom target, a library's archives
#   (`:static`, `:static.export`, in one invocation with the module's own facet, which builds), and
#   a library's and a module's shared library (`:shared`, `:dynlib`). The symbol audit's lean-cc text
#   anchor is exactly the record's (another tag, offset, type or section, a second copy, a global
#   one, another name at the function's address: edited copies of `Examples.Mix`'s object).
# - Publication: building the facets again gives the same records (`unit.json`), at the same
#   published paths, with the same object, AST record and proof identity.
# - In a disposable copy of the checkout, built with the artifact cache off (the fixtures that
#   change files): a wrong pin (a scratch installation whose `pin.json` gives another digest, or
#   another commit, under the fixed root that only the fixture library `CLvccPin` reads) is refused
#   before lean-cc runs; a publication with a damaged identity is not reused; and a comment-only
#   edit of a clang unit (`Stable.Comment`, with its record updated) gives a second record under its
#   own key, beside the first, unchanged; and the records' must-fail fixtures (`CRejectRecords`,
#   which builds first): a C file edited after its record was written, a missing manifest, a
#   manifest replaced by a symbolic link, and the copy's checkout of lean-c-frontend patched so that
#   `lean-cfront-embed headers` writes a header with other bytes than the record's (refused as a
#   checkout whose files are not the pinned commit's); and a workspace whose `LeanCFrontend` is at
#   another commit than the pin (a commit of the same tree, in the copy).
# - The must-build fixtures of `CAcceptFacet`: an attribute argument named `alias`, an inline unit
#   that includes a sibling named `unit.c`, `__FILE__` and `__BASE_FILE__` under the unit's name, a unit that
#   branches on a macro of `lean.h` (`Accept.DeclsApart`: the declarations are preprocessed
#   apart), one that branches on clang's own predefined macros (`Accept.Predefined`), and an
#   inline unit that includes the file at its own logical name (`Accept.InlineSelf`), a header
#   whose path starts with an inner root's directory name (`Accept.PrefixSep`), and a unit whose
#   manifest has no `<stdint.h>` (`Accept.NoStdint`: the declarations need no header), and a
#   unit whose manifest defines macros of several parameters (`Accept.MacroParams`), and bindings
#   stated with `LeanCImplementsFrom Inv`, an applied and a constant `Inv` (`Accept.ImplFrom`,
#   `Accept.ImplFromConst`), and a declaration whose type spells the scalar through aliases
#   (`Accept.Alias`); and of
#   `CAcceptMachine`, a unit whose manifest has a machine root, `vx_fixture`
#   (`Accept.MachineRoot`, bound by `machine.local.json`, which this script writes if absent), also
#   built from a consumer workspace that requires this package, with a binding relative to it;
#   and of `CAcceptLvcc`: an `lvcc` unit whose conditionals clang and lean-cc's own preprocessing
#   decide differently (`Accept.LvccView`: lean-cc compiles clang's branch), and an `lvcc` unit in
#   the file `@lvcc_at.c` calling allowed builtins (`Accept.LvccAt`), and `lvcc` units in files with
#   249- and 250-byte names (`Accept.LvccLong249`, `Accept.LvccLong250`; 250 is the longest a unit
#   can have, its expected record's name being 5 bytes longer).
# - The fixtures of `CGlibc`, in the disposable copy: units that include `lean.h` under
#   lean-ffi-proofs' header profile (no elementwise builtins, the minimal `<math.h>`: `lean.h` then
#   includes the frontend's `<math.h>`, and the C library's, under the machine root `vx_usr`, bound
#   to /usr/include, merged with its multiarch directory if any, in the copy only, with the records
#   written there for this host's headers). Must build: lean-ffi-proofs' FNV-1a (`Glibc.Fnv1a`)
#   and `lean.h`'s file-scope `;` at the pinned `-std=gnu17` (`Glibc.LeanHeader`); must fail: an
#   `lvcc` unit that includes `lean.h` (`Glibc.LvccLeanHeader`).
# Exit status: 0 if every check passes, 1 otherwise.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
repo=$root
cd "$root/c"
fails=0
fail() { echo "c-backend: $*" >&2; fails=$((fails + 1)); }
has() { printf '%s\n' "$1" | grep -F -- "$2" >/dev/null; }

# The local binding of `Accept.MachineRoot`'s machine root `vx_fixture` (never checked in:
# lean-c-frontend's binding files are the machine's), relative to the working directory: written if
# it is absent (and removed at the end), used if it is this one, and otherwise left alone, and the
# fixture fails.
machineBinding=tests/Accept/machine.local.json
machineFile="$root/c/$machineBinding"
machineWant='{"format":"cfrontend/roots","version":1,"roots":{"vx_fixture":"tests/Accept/machine_inc"}}'
machineOurs=0
trap '[ "$machineOurs" = 1 ] && rm -f "$machineFile"' EXIT
if [ ! -e "$machineBinding" ]; then
  printf '%s\n' "$machineWant" > "$machineBinding"; machineOurs=1
elif [ "$(cat "$machineBinding")" != "$machineWant" ]; then
  fail "$machineBinding exists with another binding; it is left as it is, so Accept.MachineRoot cannot run"
fi

# The lakefile's `require LeanCFrontend` and `frontendRev` give one commit.
req=$(grep -A1 '^require LeanCFrontend' lakefile.lean | grep -oE '"[0-9a-f]{40}"')
pin=$(grep -E '^def frontendRev' lakefile.lean | grep -oE '"[0-9a-f]{40}"')
[ -n "$req" ] && [ "$req" = "$pin" ] ||
  fail "the lakefile's \`require LeanCFrontend\` ($req) and \`frontendRev\` ($pin) differ"

# The two copies of the line splicing (the lakefile imports no module of its package): the
# lakefile's raw lexical scan and the units check's raw query scan splice alike.
spliceDef() { awk '/^def spliceLines/{p=1} p&&/^$/{exit} p' "$1"; }
[ -n "$(spliceDef lakefile.lean)" ] &&
  [ "$(spliceDef lakefile.lean)" = "$(spliceDef VerifiedExternCTools/Units.lean)" ] ||
  fail "\`spliceLines\` differs between lakefile.lean and VerifiedExternCTools/Units.lean"
# And of the inert pragmas: the units check drops these, the snapshot scan admits these on a
# system header's lines.
inertDef() { awk '/^def inertPragma/{p=1} p&&/^$/{exit} p' "$1"; }
[ -n "$(inertDef lakefile.lean)" ] &&
  [ "$(inertDef lakefile.lean)" = "$(inertDef VerifiedExternCTools/Units.lean)" ] ||
  fail "\`inertPragma\` differs between lakefile.lean and VerifiedExternCTools/Units.lean"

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
trap 'chmod -R u+w "$tmp" 2>/dev/null; rm -rf "$tmp"; [ "$machineOurs" = 1 ] && rm -f "$machineFile"' EXIT
if ! out=$(lake build Examples:static Examples.Mix:verified_extern.o Examples.Rotl:verified_extern.o \
    ExamplesDemo:verified_extern.o ExamplesDifftest:verified_extern.o 2>&1); then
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
# passes; another tag, the anchor at another offset, a second copy, a global anchor, another local
# name at `vx_mix`'s address, the anchor as a function, and the anchor in another section are refused.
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
    "alias:--add-symbol vx_mix_alias=.text:0,local" \
    "type:--strip-symbol $anchor --add-symbol $anchor=.text:0,local,function" \
    "section:--strip-symbol $anchor --add-symbol $anchor=.note.vcc.unit:0,local"; do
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
lake build Examples.Mix:verified_extern.o Examples.Rotl:verified_extern.o >/dev/null 2>&1 ||
  fail "the facets of ExamplesLvcc failed on the second build"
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
expectLean NotLiteral "the unit \`Reject.NotLiteral.unit\` must be defined by \`include_c \"…\" using \"…\"\` or \`inline_c … using \"…\"\`, literally"
expectLean InlineNotLiteral "the unit \`Reject.InlineNotLiteral.unit\` must be defined by \`include_c \"…\" using \"…\"\` or \`inline_c … using \"…\"\`, literally"

# What lean-c-frontend itself refuses to elaborate, so that no unit can hold it: no record is
# written (the update fails), so no module can freeze it.
for spec in "bom_line.c|src/bom_line.c:1:4: error: expected ';' after declaration, found '#'" \
    "builtin_file.c|the builtin '__builtin_FILE' is not supported [unsupported.builtin]" \
    "constructor.c|attribute 'constructor' is not supported [unsupported.attribute]" \
    "bit_field_generic.c|the elaboration profile rejects GCC's types of bit-field widths (the controlling expression of _Generic) [profile.bit-field-type]"; do
  IFS='|' read -r f want <<< "$spec"
  if out=$(lake exe lean-cfront-embed update tests/Reject/c.json "$f" 2>&1); then
    rm -f "tests/Reject/c.records/$f.json"; fail "lean-c-frontend elaborated tests/Reject/$f"
  elif has "$out" "$want"; then echo "c-backend: tests/Reject/$f: lean-c-frontend refuses it"
  else fail "lean-c-frontend refused tests/Reject/$f, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
done
expectLean CrossModule "c backend: the unit \`Examples.Fnv1a.unit\` is declared in another module; milestone 1's units must be declared in the binding's own module"
expectLean NotScalar "c backend: parameter 1 is \`borrowed\`; the C backend takes scalar signatures only"
# The statement's shape, `LeanCImplements units sym (LeanFnSpec.of sig f)` (lean-ffi-proofs
# decision 18 a).
expectLean WrongHead "verified_extern: no backend is registered for \`Reject.WrongHead.Impl\`, the head of the statement of \`Reject.WrongHead.f.spec\`"
expectLean SpecNotOf "the spec must be \`LeanFFI.LeanFnSpec.of sig f\`, literally, but it is"
expectLean SigNotLiteral "the signature must be a literal \`LeanFFI.LeanSig.mk [args] res\`"
# (`has` matches one line: these two errors print expressions on lines of their own.)
expectLean NotTheDecl "not \`Reject.NotTheDecl.f\`"
expectLean SigMismatch "but \`Reject.SigMismatch.f\` has the type"
# The decoder on statements of the wrong arity, built by hand (none elaborates).
# The decoder on statements of the wrong arity, built by hand (none elaborates): one case per file,
# each with one error, which must be the arity error at its own head.
arity="the statement is neither \`LeanFFI.LeanCImplements units sym spec\`, with its three arguments, nor \`LeanFFI.LeanCImplementsFrom Inv units sym spec\`, with its four, but"
expectArity() {
  f=$1; head=$2
  if out=$(TMPDIR="$tmp" lake lean "tests/Reject/$f.lean" 2>&1); then
    fail "tests/Reject/$f.lean was accepted"; return
  fi
  errs=$(printf '%s\n' "$out" | grep -F "tests/Reject/$f.lean:" | grep -F ": error: " || true)
  if [ "$(printf '%s\n' "$errs" | grep -c .)" != 1 ] || ! has "$errs" "$arity" ||
      ! printf '%s\n' "$out" | grep -A1 -F -- "$arity" | grep -F -- "$head" >/dev/null; then
    fail "tests/Reject/$f.lean was not rejected with exactly the arity error at \`$head\`:"
    printf '%s\n' "$out" >&2; return
  fi
  echo "c-backend: tests/Reject/$f.lean: rejected as expected"
}
expectArity FromArity "  LeanFFI.LeanCImplementsFrom [unit] \"vx_reject_scalar\""
expectArity ImplementsArity "  @LeanFFI.LeanCImplements Inv [unit] \"vx_reject_scalar\""
expectLean StructWrapper "but \`Reject.StructWrapper.f\` has the type"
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
      "gives the dialect \`c17\`; the C backend compiles \`gnu17\` only (\`-std=gnu17\`), so the manifest must give it" \
      "does not define \`NDEBUG\`; the C backend requires it for C externs" \
      "the value of the unit \`Reject.Payload.unit\` is not the one \`include_c\` or \`inline_c\` gives" \
      "the unit \`Reject.HasIncludeDots.unit\` looks for \`no_such_dir/../stddef.h\`" \
      "the unit \`Reject.HasAttribute.unit\` names \`__has_attribute\`: clang evaluates it itself" \
      "of the unit \`Reject.AliasRoot.unit\` has the roots \`src\` and \`inc\` at one directory" \
      "the C unit \`Reject.QueryAlias.unit\` of \`Reject.QueryAlias\`: verified_extern_c_units: clang's preprocessing of the unit is not lean-c-frontend's" \
      "the C unit \`Reject.Fenv.unit\` of \`Reject.Fenv\`: verified_extern_c_units: lean-c-frontend's preprocessing has the pragma \`#pragma STDC FENV_ACCESS ON\`" \
      "the C unit \`Reject.PragmaOp.unit\` of \`Reject.PragmaOp\`: verified_extern_c_units: lean-c-frontend's preprocessing has the pragma \`#pragma STDC FP_CONTRACT OFF\`" \
      "the C unit \`Reject.ConstantP.unit\` of \`Reject.ConstantP\`: verified_extern_c_units: the builtin \`__builtin_constant_p\`, which clang and lean-c-frontend are not known to evaluate alike" \
      "the C unit \`Reject.Ucn.unit\` of \`Reject.Ucn\`: verified_extern_c_units: lean-c-frontend's preprocessing has the universal character name \`\\u03b1\`" \
      "of the unit \`Reject.NoBitFieldProfile.unit\` does not reject \`bit-field-type\`" \
      "the C unit \`Reject.ExpectHint.unit\` of \`Reject.ExpectHint\`: verified_extern_c_units: \`__builtin_expect\` not called as \`__builtin_expect(…, <integer literal>)\`" \
      "verified_extern: the C unit \`Reject.PragmaOnce.unit\` of \`Reject.PragmaOnce\` uses the directive \`#pragma\`, in" \
      "the C unit \`Reject.ExplicitUndef.unit\` of \`Reject.ExplicitUndef\`: verified_extern_c_units: clang's predefined macros are not lean-c-frontend's for the unit's manifest: clang predefines \`#define __lean_cfront_has_extension_c_atomic 1\`, which lean-c-frontend's set undefines" \
      "the C unit \`Reject.PredefModule.unit\` of \`Reject.PredefModule\`: verified_extern_c_units: clang's predefined macros are not lean-c-frontend's for the unit's manifest: lean-c-frontend predefines \`#define __lean_cfront_elementwise_builtins 1\`, which clang does not define" \
      "the unit \`Reject.WideBitField.unit\` has the bit-field \`x\` of \`struct wide\`, of width 40 and a type of 64 bits" \
      "verified_extern: the C unit \`Reject.AsmLabel.unit\` of \`Reject.AsmLabel\` uses \`__asm__\`" \
      "verified_extern: the C unit \`Reject.GnuAsm.unit\` of \`Reject.GnuAsm\` uses \`asm\`" \
      "verified_extern: the C unit \`Reject.LineMarker.unit\` of \`Reject.LineMarker\` uses the directive \`#line\`" \
      "verified_extern: the C unit \`Reject.DigraphLine.unit\` of \`Reject.DigraphLine\` uses the digraph \`%:\`" \
      "verified_extern_c_units: lean-c-frontend warns about the unit \`Reject.Warning.unit\`: src/warning.c:3:2: warning: #warning \"reject: a preprocessor warning\" [cpp.warning]" \
      "verified_extern_c_units: lean-c-frontend warns about the unit \`Reject.SysWarning.unit\`: vxsys/vx_sys_warning.h:3:2: warning: #warning \"reject: a warning in a system header\" [cpp.warning]" \
      "verified_extern: the C unit \`Reject.SysSplice.unit\` of \`Reject.SysSplice\` uses the directive \`#line\`, in \`$(pwd)/tests/Reject/sys_inc/vx_sys_splice.h\`" \
      "verified_extern: the C unit \`Reject.SysApostrophe.unit\` of \`Reject.SysApostrophe\` uses the directive \`#line\`, in \`$(pwd)/tests/Reject/sys_inc/vx_sys_apos.h\`" \
      "verified_extern: the C unit \`Reject.SysHeaderPragma.unit\` of \`Reject.SysHeaderPragma\` uses the line marker \`# 4 \"$(pwd)/tests/Reject/user_inc/vx_user_pragma.h\" 3\`, which gives \`$(pwd)/tests/Reject/user_inc/vx_user_pragma.h\`, a user file, the status of a system header, in the unit's" \
      "verified_extern: the C unit \`Reject.SysNul.unit\` of \`Reject.SysNul\` uses the character U+0, outside printable ASCII, in \`$(pwd)/tests/Reject/sys_inc/vx_sys_nul.h\`" \
      "verified_extern: the C unit \`Reject.SysNonAscii.unit\` of \`Reject.SysNonAscii\` uses the character U+e9, outside printable ASCII, outside a comment, in \`$(pwd)/tests/Reject/sys_inc/vx_sys_nonascii.h\`" \
      "verified_extern: the C unit \`Reject.SysImpersonate.unit\` of \`Reject.SysImpersonate\` uses the directive \`#1\`, in \`$(pwd)/tests/Reject/sys_inc/vx_sys_impersonate.h\`" \
      "verified_extern: the C unit \`Reject.SysQueryRead.unit\` of \`Reject.SysQueryRead\`: clang read the file $(pwd)/tests/Reject/sys_inc/vx_sys_empty.h, which its record does not pin (the frontend did not read it)" \
      "verified_extern_c_units: lean-c-frontend warns about the unit \`Reject.WideEnum.unit\`: src/wide_enum.c:4:13: warning: enumerator value for 'WIDE_A' is outside the range of int [enum.value-out-of-range]" \
      "verified_extern: the C unit \`Reject.SplitDigraph.unit\` of \`Reject.SplitDigraph\` uses the digraph \`%:\`" \
      "error: expansion of date or time macro is not reproducible [-Werror,-Wdate-time]" \
      "verified_extern: the C unit of \`Reject.SetAlias\` has the symbol \`reject_second_name\` at the address of \`vx_reject_set_alias\`; a verified symbol may have no second name" \
      "verified_extern: the C unit of \`Reject.Data\` defines \`vx_reject_data\` as a \`OBJECT\` symbol; a verified symbol must be a function (\`FUNC\`)" \
      "verified_extern: the C unit of \`Reject.CallsVerified\` refers to \`vx_fnv1a_word\`, in the verified prefix \`vx_\`" \
      "verified_extern: the C unit of \`Reject.Whitespace\` has the global or undefined symbol \`reject helper\`, which is not a C identifier" \
      "verified_extern_read: Examples.Fnv1a: \`Examples.Fnv1a.fnv1a\` is replaced by the \`@[csimp]\` lemma \`Reject.Override.fnv1a_eq_other\`" \
      "verified_extern_read: Reject.OtherExtern: \`Reject.OtherExtern.fake\` has the extern entry \`vx_fnv1a_word\`, in a verified prefix, but is not a checked verified binding" \
      ; do
    if has "$out" "$want"; then echo "c-backend: CRejectFacet: refused with \`$want\`"
    else fail "CRejectFacet failed, but not with \`$want\`"; fi
  done
  for m in WrongType ExtraGlobal Undefined SecondName AsmLabel SetAlias Data CallsVerified Whitespace Dialect Debug Payload HasIncludeDots HasAttribute AliasRoot QueryAlias LineMarker DigraphLine Warning SplitDigraph Time Override OtherExtern GnuAsm Fenv PragmaOp ConstantP Ucn NoBitFieldProfile WideBitField ExpectHint PragmaOnce PredefModule ExplicitUndef SysWarning SysSplice SysNul SysQueryRead WideEnum SysApostrophe SysHeaderPragma SysNonAscii SysImpersonate; do
    has "$out" "- verified_extern_c/Reject.$m:verified_extern.o" ||
      fail "CRejectFacet: the facet of Reject.$m did not fail"
  done
  [ "$fails" -eq 0 ] || printf '%s\n' "$out" >&2
fi

# The `lvcc` must-fail fixtures, a throwaway build of each module's facet (an archive of `lvcc`
# units is refused as such).
lvccrej="ThreadLocal Mixed Reserved ConstantP BuiltinDecl BuiltinLabel UnusedLocal UndefLinux Expect ClangBuiltinDecl ClangBuiltinLabel"
# shellcheck disable=SC2046
if out=$(LAKE_ARTIFACT_CACHE=false lake build $(for m in $lvccrej; do echo "RejectLvcc.$m:verified_extern.o"; done) 2>&1); then
  fail "CRejectLvcc built"
else
  for want in \
      "verified_extern: lean-cc did not compile the C unit \`RejectLvcc.ThreadLocal.unit\` of \`RejectLvcc.ThreadLocal\` (the \`lvcc\` compiler takes units inside lean-cc's current language slices only)" \
      "<stdin>:4:31: error: the global 'last' is thread-local; thread-local storage is a later slice [slice.global]" \
      "verified_extern: the C unit \`RejectLvcc.Reserved.unit\` of \`RejectLvcc.Reserved\` uses, after clang's preprocessing, the identifier \`__PIE__\`, which \`lean-cc\`'s preprocessor may define as a macro" \
      "verified_extern: the C unit \`RejectLvcc.UndefLinux.unit\` of \`RejectLvcc.UndefLinux\` uses, after clang's preprocessing, the identifier \`linux\`, which \`lean-cc\`'s preprocessor may define as a macro" \
      "verified_extern: \`RejectLvcc.Mixed\` binds symbols of its C unit with the compilers [clang, lvcc]" \
      "verified_extern: the C unit \`RejectLvcc.ConstantP.unit\` of \`RejectLvcc.ConstantP\`: verified_extern_c_units: the builtin \`__builtin_constant_p\`, which clang and lean-c-frontend are not known to evaluate alike" \
      "verified_extern: the C unit \`RejectLvcc.Expect.unit\` of \`RejectLvcc.Expect\` uses, after clang's preprocessing, the builtin \`__builtin_expect\`, which clang and lean-cc are not known to evaluate alike" \
      "verified_extern: the C unit \`RejectLvcc.BuiltinDecl.unit\` of \`RejectLvcc.BuiltinDecl\` declares \`__builtin_popcount\` (a declaration or a label), a name reserved to the implementation; an \`lvcc\` unit may name a builtin only to call it" \
      "verified_extern: the C unit \`RejectLvcc.BuiltinLabel.unit\` of \`RejectLvcc.BuiltinLabel\` declares \`__builtin_popcount\` (a declaration or a label)" \
      "error: unused variable 'unused' [-Werror,-Wunused-variable]" \
      "verified_extern: the C unit \`RejectLvcc.ClangBuiltinDecl.unit\` of \`RejectLvcc.ClangBuiltinDecl\` declares \`__builtin_popcount\` (a declaration or a label), a builtin's name" \
      "verified_extern: the C unit \`RejectLvcc.ClangBuiltinLabel.unit\` of \`RejectLvcc.ClangBuiltinLabel\` declares \`__builtin_popcount\` (a declaration or a label), a builtin's name" \
      ; do
    if has "$out" "$want"; then echo "c-backend: CRejectLvcc: refused with \`$want\`"
    else fail "CRejectLvcc failed, but not with \`$want\`"; fi
  done
  for m in $lvccrej; do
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
# The other fetches of an `lvcc` unit that the `verified_extern.o` facet refuses (best-effort: the
# image check is the authority on the link): an executable's own `-rdynamic` and a clang
# configuration file in its link arguments, a library's archive and its archive for exported links
# (in one invocation, with the module's own facet, which builds), and a library's and a module's
# shared library. Throwaway builds.
fetched="which cannot give its verified symbols hidden visibility, but it is fetched for"
for spec in "c_reject_lvcc_rdynamic|Examples.Mix|the link of \`Flags.LvccRdynamic\`, whose link argument \`-rdynamic\` exports its symbols" \
    "c_reject_lvcc_config|Examples.Mix|the link of \`Flags.LvccConfig\`, whose link argument \`--config=vx-lvcc-export.cfg\` exports its symbols (or may)" \
    "c_reject_lvcc_link_libs|Examples.Mix|the link of \`Flags.LvccLinkLibs\`, which links shared libraries (\`moreLinkLibs\`)" \
    "c_reject_lvcc_fetch|Examples.Mix|\`verified_extern_c/c_reject_lvcc_fetch\`, which is not Lake's own link of an executable" \
    "CRejectLvccShared:shared|Shared.LvccLib|the shared library of \`CRejectLvccShared\` (\`CRejectLvccShared:shared\`)" \
    "Shared.LvccLib:dynlib|Shared.LvccLib|the shared library of the module \`Shared.LvccLib\` (\`Shared.LvccLib:dynlib\`"; do
  IFS='|' read -r t m what <<< "$spec"
  want="verified_extern: the unit of \`$m\` is compiled by lean-cc (\`lvcc\`), $fetched $what"
  if out=$(LAKE_ARTIFACT_CACHE=false lake build "$t" 2>&1); then fail "$t built"
  elif has "$out" "$want"; then echo "c-backend: $t: an lvcc unit fetched for it: refused"
  else fail "$t failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
done
if out=$(LAKE_ARTIFACT_CACHE=false lake build Shared.LvccLib:verified_extern.o CRejectLvccShared:static \
    CRejectLvccShared:static.export 2>&1); then
  fail "CRejectLvccShared:static and :static.export built"
else
  for what in "the archive \`CRejectLvccShared:static\`, which cannot record how it will be linked" \
      "the archive \`CRejectLvccShared:static.export\`, of objects for links with exported symbols"; do
    want="verified_extern: the unit of \`Shared.LvccLib\` is compiled by lean-cc (\`lvcc\`), $fetched $what"
    if has "$out" "$want"; then echo "c-backend: CRejectLvccShared: refused for $what"
    else fail "CRejectLvccShared's archives failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
  done
  if has "$out" "- verified_extern_c/Shared.LvccLib:verified_extern.o"; then
    fail "the facet of Shared.LvccLib failed in the same invocation"
  else echo "c-backend: Shared.LvccLib's own facet builds in the same invocation"; fi
fi

# The fixtures that change files (a publication's identity, a C unit, the fixture pin root) run in
# a disposable copy of this checkout's files (tracked and untracked, without `.lake`), built with
# Lake's artifact cache off, so they never touch this checkout's publications, files or fixture
# root, nor another run's. Removed on exit.
scratch="$tmp/scratch"
mkdir -p "$scratch/c/.lake/lean-cc"
git -C "$repo" ls-files -z --cached --others --exclude-standard -- c core scripts |
  (cd "$repo" && tar --null -T - -cf -) | tar -C "$scratch" -xf -
# The dependencies' checkouts (lean-c-frontend at the pinned commit: the same sources, with their
# git directories, which Lake reads for the revision), so that the copy needs no network; their
# builds are the copy's own.
mkdir -p "$scratch/c/.lake/packages"
for d in "$repo"/c/.lake/packages/*; do
  p=c/.lake/packages/$(basename "$d")
  { git -C "$repo/$p" ls-files -z; printf '.git\0'; } | (cd "$repo/$p" && tar --null -T - -cf -) |
    { mkdir -p "$scratch/$p"; tar -C "$scratch/$p" -xf -; }
done
cp -a "$lccdir" "$scratch/c/.lake/lean-cc/"
(
cd "$scratch/c"
export LAKE_ARTIFACT_CACHE=false
fails=0
# A wrong pin, on scratch installations: the modules of `CLvccPin` take the lean-cc under
# `.lake/lean-cc-fixture` (a fixed root, which no other module reads). A copy of the installation
# compiles `Pin.Lvcc`; a copy whose `pin.json` gives another digest, or another commit, is refused
# before lean-cc runs, while `Examples.Mix` still builds with the (scratch copy's) live installation.
rev=$(tr -d '[:space:]' < lean-cc-rev)
fix=.lake/lean-cc-fixture
pininstall() {
  rm -rf "$fix"; mkdir -p "$fix/$rev"
  cp "$lccdir/lean-cc" "$fix/$rev/lean-cc"
  case "$1" in
    copy) cp "$lccdir/pin.json" "$fix/$rev/pin.json" ;;
    sha256) jq --arg v "$(printf '0%.0s' $(seq 64))" '.sha256 = $v' "$lccdir/pin.json" > "$fix/$rev/pin.json" ;;
    rev) jq --arg v "$(printf 'f%.0s' $(seq 40))" '.rev = $v' "$lccdir/pin.json" > "$fix/$rev/pin.json" ;;
  esac
}
pininstall copy
pu=.lake/build/verified_extern/Pin.Lvcc/unit.json
if out=$(lake build Pin.Lvcc:verified_extern.o 2>&1) &&
    [ "$(jq -r .lvcc.leanCc.path "$pu")" = "$(pwd)/$fix/$rev/lean-cc" ]; then
  echo "c-backend: CLvccPin: a scratch copy of the installation compiles Pin.Lvcc"
else fail "CLvccPin: Pin.Lvcc did not build with a scratch copy of the installation:"; printf '%s\n' "$out" >&2; fi
# A publication is reused only whole: with its proof identity damaged, the facet refuses the
# directory, and builds it again once it is removed (`Pin.Lvcc`'s, a fixture's publication).
if [ -f "$pu" ]; then
  cp "$pu" "$tmp/pin-1.json"
  pub=$(dirname "$(jq -r .object "$pu")")
  printf 'damaged\n' > "$pub/identity.json"
  if out=$(lake build Pin.Lvcc:verified_extern.o 2>&1); then
    fail "the facet reused a publication whose identity.json was damaged"
  elif has "$out" "verified_extern: $pub does not hold the object (and record) its name gives"; then
    echo "c-backend: a publication with a damaged identity is not reused"
  else fail "with a damaged identity.json, the facet failed, but not as expected:"; printf '%s\n' "$out" >&2; fi
  rm -rf "$pub"
  lake build Pin.Lvcc:verified_extern.o >/dev/null 2>&1 && cmp -s "$tmp/pin-1.json" "$pu" ||
    fail "Pin.Lvcc did not build its publication again"
fi
for spec in "sha256:has the SHA-256 $(jq -r .sha256 "$lccdir/pin.json"), not the $(printf '0%.0s' $(seq 64)) that" \
    "rev:names the commit \`$(printf 'f%.0s' $(seq 40))\`, not"; do
  k=${spec%%:*}; want=${spec#*:}
  pininstall "$k"
  if out=$(lake build Pin.Lvcc:verified_extern.o 2>&1); then
    fail "the facet built an lvcc unit with a pin.json of another $k"
  elif has "$out" "verified_extern: \`Pin.Lvcc\` selects the \`lvcc\` compiler, but" && has "$out" "$want"; then
    echo "c-backend: a pin of another $k: refused"
  else
    fail "with a pin of another $k, the facet failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2
  fi
done
if lake build Examples.Mix:verified_extern.o >/dev/null 2>&1 &&
    [ "$(jq -r .lvcc.leanCc.path .lake/build/verified_extern/Examples.Mix/unit.json)" = "$(pwd)/$lccdir/lean-cc" ]; then
  echo "c-backend: Examples.Mix builds with the live installation beside a wrong fixture pin"
else fail "Examples.Mix did not build with the live installation beside a wrong fixture pin"; fi
# Identical object bytes, two records: a comment-only edit of the clang unit of `Stable.Comment`
# changes the source hash but not the object, and is published under a key of its own; the first
# publication is left as it was.
sc=tests/Stable/comment.c
su=.lake/build/verified_extern/Stable.Comment/unit.json
if lake build Stable.Comment:verified_extern.o >/dev/null 2>&1; then
  cp "$su" "$tmp/comment-1.json"
  pub1=$(dirname "$(jq -r .object "$su")")
  cp "$pub1/unit.json" "$tmp/comment-pub1.json"
  printf '/* a comment-only edit */\n' >> "$sc"
  lake exe lean-cfront-embed update tests/Stable/c.json comment.c >/dev/null 2>&1 ||
    fail "the record of Stable.Comment could not be updated after a comment-only edit"
  if lake build Stable.Comment:verified_extern.o >/dev/null 2>&1; then
    pub2=$(dirname "$(jq -r .object "$su")")
    if [ "$pub1" != "$pub2" ] && [ "$(jq -r .sha256 "$su")" = "$(jq -r .sha256 "$tmp/comment-1.json")" ] &&
        [ "$(jq -r '.units[0].sourceHash' "$su")" != "$(jq -r '.units[0].sourceHash' "$tmp/comment-1.json")" ] &&
        cmp -s "$pub1/unit.json" "$tmp/comment-pub1.json" && cmp -s "$pub2/unit.json" "$su"; then
      echo "c-backend: the same object bytes with another source hash: two records, each published under its own key"
    else fail "a comment-only edit did not give a second publication beside the first, unchanged"; fi
  else fail "Stable.Comment did not build after a comment-only edit"; fi
else fail "Stable.Comment did not build"; fi
# The records' must-fail fixtures (`CRejectRecords`, which has no `cRecords` target, so that the
# change reaches the facet): each builds, then fails its facet once its file or its manifest is
# changed; and every facet fails once the pinned `lean-cfront-embed headers` is changed in the
# copy's checkout of lean-c-frontend (`Drift.Header`, whose record reads a frontend header): the
# checkout's files are not the pinned commit's.
if out=$(lake build CRejectRecords:static 2>&1); then
  echo "c-backend: CRejectRecords builds before its changes"
  printf '/* an edit after the record was written */\n' >> tests/Drift/edit.c
  rm tests/Drift/missing.json
  cp tests/Drift/symlink.json tests/Drift/symlink-copy.json
  rm tests/Drift/symlink.json && ln -s symlink-copy.json tests/Drift/symlink.json
  drift() {
    m=$1; want=$2
    if out=$(lake build "Drift.$m:verified_extern.o" 2>&1); then fail "Drift.$m built after its change"
    elif has "$out" "$want"; then echo "c-backend: Drift.$m: refused as expected"
    else fail "Drift.$m failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
  }
  drift Edit "the record $(pwd)/tests/Drift/edit.records/edit.c.json of the unit \`Drift.Edit.unit\` does not hold on the disk any more: src/edit.c: the file's bytes differ from the expected record"
  drift Missing "the manifest $(pwd)/tests/Drift/missing.json of the unit \`Drift.Missing.unit\` does not exist"
  drift Symlink "the manifest of the unit \`Drift.Symlink.unit\`: $(pwd)/tests/Drift/symlink.json: the manifest is a symbolic link"
  # The pinned `lean-cfront-embed headers`, patched in this copy only: it writes `stddef.h` with
  # other bytes, and prints their digest.
  main=.lake/packages/LeanCFrontend/LeanCFrontendEmbed/Main.lean
  python3 -I - "$main" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = "    for (n, h) in fs do IO.println s!\"{h}  {n}\"\n"
new = ("    let other := \"/* not the frontend's */\\n\"\n"
       "    IO.FS.writeFile (Pinned.joinDisk dir \"stddef.h\") other\n"
       "    for (n, h) in fs do\n"
       "      IO.println s!\"{if n == \"stddef.h\" then Sha256.hexDigest other.toUTF8 else h}  {n}\"\n")
assert old in s
open(p, "w").write(s.replace(old, new))
PY
  drift Header "the file \`LeanCFrontendEmbed/Main.lean\` of the workspace's \`LeanCFrontend\`"
  has "$out" "is not the commit \`${pin//\"/}\`'s (its bytes hash to" ||
    fail "Drift.Header was not refused for the file's bytes"
  # The same change, hidden from git's comparisons (`assume-unchanged`, which `git status` and `git
  # diff` honour): refused for the flag.
  git -C .lake/packages/LeanCFrontend update-index --assume-unchanged LeanCFrontendEmbed/Main.lean
  [ -z "$(git -C .lake/packages/LeanCFrontend status --porcelain)" ] ||
    fail "git still reports the assume-unchanged change"
  drift Header "the file \`LeanCFrontendEmbed/Main.lean\` of the workspace's \`LeanCFrontend\`"
  has "$out" "is marked assume-unchanged in git's index" ||
    fail "Drift.Header was not refused for the assume-unchanged flag"
  git -C .lake/packages/LeanCFrontend update-index --no-assume-unchanged LeanCFrontendEmbed/Main.lean
  git -C .lake/packages/LeanCFrontend checkout -q -- LeanCFrontendEmbed/Main.lean
  # A package lean-c-frontend requires, `hardwarefloat`, with a tracked file changed (one no
  # module builds from) and the frontend clean: refused for that file's bytes.
  printf '\nnot the pinned commit\n' >> .lake/packages/hardwarefloat/README.md
  drift Header "the file \`README.md\` of the workspace's \`hardwarefloat\`"
  has "$out" "is not the commit \`" || fail "the hardwarefloat drift was not refused for the bytes"
  git -C .lake/packages/hardwarefloat checkout -q -- README.md
else fail "CRejectRecords did not build before its changes:"; printf '%s\n' "$out" >&2; fi
# A consumer workspace (`consumer/ws`, two levels below the copy) that requires this package by path,
# with the copy's dependencies (`packagesDir`), builds `Accept.MachineRoot` with a binding relative
# to its own directory, the build's working directory: the record check (`cRecords`), the
# elaboration and the units check all resolve it there, not from this package's directory.
cons="$scratch/consumer/ws"
mkdir -p "$cons"
cp lean-toolchain "$cons/"
printf 'import Lake\nopen Lake DSL\npackage consumer\nrequire verified_extern_c from "%s"\n' \
  "$scratch/c" > "$cons/lakefile.lean"
python3 -I - "$scratch/c" "$cons" <<'PY'
import json, os, sys
c, cons = sys.argv[1], sys.argv[2]
m = json.load(open(os.path.join(c, "lake-manifest.json")))
pk = [{"type": "path", "scope": "", "name": "verified_extern_c", "manifestFile": "lake-manifest.json",
       "inherited": False, "dir": c, "configFile": "lakefile.lean"}]
for p in m["packages"]:
    q = dict(p, inherited=True)
    if q["type"] == "path":
        q["dir"] = os.path.normpath(os.path.join(c, q["dir"]))
    pk.append(q)
json.dump({"version": m["version"], "packagesDir": os.path.join(c, ".lake/packages"), "packages": pk,
           "name": "consumer", "lakeDir": ".lake", "fixedToolchain": False},
          open(os.path.join(cons, "lake-manifest.json"), "w"), indent=1)
PY
printf '{"format":"cfrontend/roots","version":1,"roots":{"vx_fixture":"../../c/tests/Accept/machine_inc"}}\n' \
  > tests/Accept/machine.local.json
if out=$(cd "$cons" && lake build Accept.MachineRoot:verified_extern.o 2>&1); then
  echo "c-backend: a consumer workspace builds Accept.MachineRoot with a binding relative to it"
else fail "a consumer workspace did not build Accept.MachineRoot:"; printf '%s\n' "$out" >&2; fi
rm -f tests/Accept/machine.local.json
# The units that include `lean.h` (`CGlibc`), with the C library's headers: the copy has no binding
# of `vx_usr` and no records (neither is checked in; the records pin this host's headers),
# so both are written here. The root is one directory, as on this host's C library: where it
# splits its headers into a multiarch directory (Debian's, Ubuntu's), the copy merges the two, the
# multiarch one over the other, as clang's search order would take them.
usrInc=/usr/include
if [ -d /usr/include/x86_64-linux-gnu ]; then
  usrInc="$scratch/usr-include"
  mkdir "$usrInc" && cp -a /usr/include/. "$usrInc/" && cp -a /usr/include/x86_64-linux-gnu/. "$usrInc/"
fi
printf '{"format":"cfrontend/roots","version":1,"roots":{"vx_usr":"%s"}}\n' "$usrInc" \
  > tests/Glibc/lean.local.json
if ! out=$(lake exe lean-cfront-embed update tests/Glibc/lean.json fnv1a.c lean_header.c \
    lvcc_lean_header.c 2>&1); then
  fail "the records of CGlibc could not be written:"; printf '%s\n' "$out" >&2
else
  # Each record reads the frontend's minimal `<math.h>` and, through its `#include_next`, the C
  # library's: the path these fixtures are for.
  for c in fnv1a.c lean_header.c lvcc_lean_header.c; do
    for h in frontend/math.h vx_usr/math.h; do
      jq -e --arg h "$h" 'any(.events[]; .read == $h)' "tests/Glibc/lean.records/$c.json" >/dev/null ||
        fail "CGlibc: the record of $c does not read $h"
    done
  done
  if out=$(lake build Glibc.Fnv1a:verified_extern.o Glibc.LeanHeader:verified_extern.o 2>&1); then
    for spec in Fnv1a:vx_glibc_fnv1a LeanHeader:vx_glibc_lean_header; do
      m=Glibc.${spec%%:*}; s=${spec#*:}
      obj=$(jq -r .object ".lake/build/verified_extern/$m/unit.json")
      if nm "$obj" | grep -E " T $s\$" >/dev/null; then echo "c-backend: CGlibc: $s built"
      else fail "CGlibc: $m does not define $s"; fi
    done
  else fail "Glibc.Fnv1a or Glibc.LeanHeader failed:"; printf '%s\n' "$out" >&2; fi
  want="verified_extern: the C unit \`Glibc.LvccLeanHeader.unit\` of \`Glibc.LvccLeanHeader\` uses, after clang's preprocessing, the identifier \`__clang_max_align_nonce1\`"
  if out=$(lake build Glibc.LvccLeanHeader:verified_extern.o 2>&1); then fail "Glibc.LvccLeanHeader built"
  elif has "$out" "$want"; then echo "c-backend: Glibc.LvccLeanHeader: refused as expected"
  else fail "Glibc.LvccLeanHeader failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
fi
# A workspace whose `LeanCFrontend` is at another commit: a commit of the same tree, which the
# copy's lake-manifest.json pins, so that Lake takes it as resolved.
fe=.lake/packages/LeanCFrontend
git -C "$fe" -c user.name=vx -c user.email=vx@invalid commit -q --allow-empty -m "another commit"
other=$(git -C "$fe" rev-parse HEAD)
python3 -I - "$other" <<'PY'
import json, sys
m = json.load(open("lake-manifest.json"))
for p in m["packages"]:
    if p["name"] == "LeanCFrontend":
        p["rev"] = sys.argv[1]
json.dump(m, open("lake-manifest.json", "w"), indent=1)
PY
want="is at the commit \`$other\`, not \`${pin//\"/}\`, which verified_extern's C backend requires"
if out=$(lake build Examples.Fnv1a:verified_extern.o 2>&1); then fail "the facet built with LeanCFrontend at $other"
elif has "$out" "$want"; then echo "c-backend: LeanCFrontend at another commit: refused as expected"
else fail "LeanCFrontend at another commit failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
exit "$fails"
) || fails=$((fails + $?))
chmod -R u+w "$scratch" && rm -rf "$scratch"

# The facet's must-build fixtures, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake build CAcceptFacet:static 2>&1); then
  syms=$(nm -A .lake/build/lib/libverified__extern__c_CAcceptFacet.a)
  for s in vx_accept_attr_args vx_accept_sibling_unit vx_accept_file_name vx_accept_decls_apart vx_accept_predefined vx_accept_inline_self vx_accept_prefix_sep vx_accept_no_stdint vx_accept_impl_choices vx_accept_expect vx_accept_macro_params vx_accept_impl_from vx_accept_impl_from_const vx_accept_alias; do
    if printf '%s\n' "$syms" | grep -E " T $s\$" >/dev/null; then echo "c-backend: CAcceptFacet: $s built"
    else fail "CAcceptFacet does not define $s"; fi
  done
else
  fail "CAcceptFacet failed:"; printf '%s\n' "$out" >&2
fi
# The machine root's (`CAcceptMachine`), with the binding above.
if out=$(LAKE_ARTIFACT_CACHE=false lake build CAcceptMachine:static 2>&1) &&
    nm -A .lake/build/lib/libverified__extern__c_CAcceptMachine.a | grep -E " T vx_accept_machine_root\$" >/dev/null; then
  echo "c-backend: CAcceptMachine: vx_accept_machine_root built"
else fail "CAcceptMachine failed:"; printf '%s\n' "$out" >&2; fi
# The `lvcc` ones (`CAcceptLvcc`), each module's facet.
if out=$(LAKE_ARTIFACT_CACHE=false lake build Accept.LvccView:verified_extern.o Accept.LvccAt:verified_extern.o \
    Accept.LvccLong249:verified_extern.o Accept.LvccLong250:verified_extern.o 2>&1); then
  for spec in LvccView:vx_accept_lvcc_view LvccAt:vx_accept_lvcc_at LvccLong249:vx_accept_lvcc_long249 \
      LvccLong250:vx_accept_lvcc_long250; do
    m=Accept.${spec%%:*}; s=${spec#*:}
    obj=$(jq -r .object ".lake/build/verified_extern/$m/unit.json")
    if nm "$obj" | grep -E " T $s\$" >/dev/null; then echo "c-backend: CAcceptLvcc: $s built"
    else fail "CAcceptLvcc: $m does not define $s"; fi
  done
else
  fail "CAcceptLvcc failed:"; printf '%s\n' "$out" >&2
fi

if [ "$fails" -ne 0 ]; then echo "c-backend: $fails check(s) failed" >&2; exit 1; fi
echo "c-backend: ok"
