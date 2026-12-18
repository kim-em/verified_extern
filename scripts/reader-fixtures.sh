#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The test reader (with the test backend's validator) accepts each of the tests' externs, naming
# each one, and rejects each fixture in core/tests/ReaderFixtures with the expected message; core's
# own reader, which knows no backend, rejects the tests' externs. Run after `lake build
# verified_extern_read verified_extern_read_test VerifiedExternTests ReaderFixtures LakeRootFixture` in core/.
set -eu
cd "$(dirname "$0")/../core"
read() { lake env .lake/build/bin/verified_extern_read_test "$@"; }
fails=0
# Every test module but the must-fail one, so that every module in which the semantic audit allows
# `vx_` externs is read (scripts/semantic-audit.sh, `--prefix vx_`).
# (Nested modules included, as Lake's `VerifiedExternTests.+` glob and the audit include them.)
mods=$(cd tests && find VerifiedExternTests -name '*.lean' | grep -vx 'VerifiedExternTests/Reject.lean' | sort | sed 's/\.lean$//; s#/#.#g')
out=$(read $mods)
for d in add mixed push sub width width2 abbr lv lvo fx; do
  printf '%s\n' "$out" | grep -qxF "verified_extern_read: VerifiedExternTests.Attr: VerifiedExternTests.Accept.$d as vx_$d: ok" ||
    { echo "reader-fixtures: VerifiedExternTests.Accept.$d was not checked" >&2; fails=$((fails + 1)); }
done
printf '%s\n' "$out" | grep -qE "^verified_extern_read: VerifiedExternTests.Attr: VerifiedExternTests.Accept.hd._@.* as vx_hygienic: ok$" ||
  { echo "reader-fixtures: the hygienic binding was not checked" >&2; fails=$((fails + 1)); }
printf '%s\n' "$out" | grep -qxF "verified_extern_read: VerifiedExternTests.ModDef: VerifiedExternTests.ModDef.dbl as vx_dbl: ok" ||
  { echo "reader-fixtures: the imported VerifiedExternTests.ModDef.dbl was not checked" >&2; fails=$((fails + 1)); }
printf '%s\n' "$out" | grep -qxF "verified_extern_read: 13 externs checked" ||
  { echo "reader-fixtures: expected 13 externs checked" >&2; fails=$((fails + 1)); }
if ! out=$(read ReaderFixtures.MidPrefix 2>&1); then
  echo "reader-fixtures: ReaderFixtures.MidPrefix was rejected:" >&2; printf '%s\n' "$out" >&2
  fails=$((fails + 1))
fi
expectWith() {
  exe=$1; want=$2; shift 2
  if out=$(lake env "$exe" "$@" 2>&1); then
    echo "reader-fixtures: $* was accepted" >&2; fails=$((fails + 1)); return
  fi
  if ! printf '%s\n' "$out" | grep -qF -- "$want"; then
    echo "reader-fixtures: $* was rejected, but not with \`$want\`:" >&2
    printf '%s\n' "$out" >&2; fails=$((fails + 1)); return
  fi
  echo "reader-fixtures: $*: rejected as expected"
}
expect() { expectWith .lake/build/bin/verified_extern_read_test "$@"; }
F=ReaderFixtures
expectWith .lake/build/bin/verified_extern_read "records the backend \`VerifiedExternTests.test\`, which this reader does not know" VerifiedExternTests.Attr
expect "is registered as the extern \`vx_fault_symbol\`, but its manifest records \`vx_fault_symbol_other\`" $F.FaultSymbol
expect "is registered as the extern \`vx_fault_symbol\`" $F.Transitive
expect "the final IR signature of \`ReaderFixtures.FaultSignature.f\` is \`(UInt64, owned) → UInt64\`, but its manifest records \`(UInt64, borrowed) → UInt64\`" $F.FaultSignature
expect "records the C prototype \`void uint64_t vx_fault_cPrototype(uint64_t);\`" $F.FaultCPrototype
expect "records the module \`Other.Module\`" $F.FaultModule
expect "records the declaration \`ReaderFixtures.FaultDecl.f.other\`" $F.FaultDecl
expect "is not defined as its recorded prototype \`ReaderFixtures.FaultPrototype.f.prototype.other\`" $F.FaultPrototype
expect "the spec \`trivial\` of \`ReaderFixtures.FaultSpec.f\` does not state \`TestImpl\`" $F.FaultSpec
expect "records the backend \`Other.backend\`, which this reader does not know" $F.FaultBackend
expect "is replaced by the \`@[csimp]\` lemma \`ReaderFixtures.LaterCSimp.add_eq_fast\`" $F.LaterCSimp
expect "\`ReaderFixtures.ExportClash.clash\` is exported as \`vx_add\`, in the verified prefix \`vx_\`" $F.ExportClash
expect "\`ReaderFixtures.InlineClash.viaInline\` has an inline extern pattern that contains the verified prefix \`vx_\`" $F.InlineClash
expect "\`ReaderFixtures.InlineHazard.pasted\` has an inline extern pattern with \`#\` other than an argument placeholder" $F.InlineHazard
expect "has the extern entry \`\" vx_add\"\`, which is not a single canonical C identifier" $F.BadExternName
expect "\`ReaderFixtures.PrefixExtern.unverified\` has the extern entry \`vx_unverified\`, in a verified prefix, but is not a checked verified binding" $F.PrefixExtern
expect "the spec \`ReaderFixtures.SpecOther.other.spec\` states the symbol \`vx_spec_other_elsewhere\`, but the manifest of \`ReaderFixtures.SpecOther.f\` records \`vx_spec_other\`" $F.SpecOther
expect "the symbol \`vx_dup\` is bound to both" $F.DupA $F.DupB
# The attribute leaves the axioms of a proof in an imported module's private part to the reader
# (VerifiedExtern/Attr.lean): the fixture builds, and the reader refuses it.
expect "the spec \`ReaderFixtures.HiddenAxiomProof.f.spec\` of \`ReaderFixtures.HiddenAxiom.f\` depends on [ReaderFixtures.HiddenAxiomProof.hidden]" $F.HiddenAxiom
expect "the spec \`ReaderFixtures.SpecResult.other.spec\` states a \`owned\` result, but the manifest of \`ReaderFixtures.SpecResult.f\` records \`scalar\`" $F.SpecResult
expect "\`ReaderFixtures.InlineRange.outOfRange\` has an inline extern pattern with the placeholder \`#3\` outside the 1 arguments" $F.InlineRange
expect "\`ReaderFixtures.InlinePaste.pasted\` has an inline extern pattern with the placeholder \`#1\` next to an identifier character" $F.InlinePaste
expect "\`ReaderFixtures.LocalCSimp.add_eq_fast\` states \`@VerifiedExternTests.Accept.add = @ReaderFixtures.LocalCSimp.fast\`" $F.LocalCSimp
expect "\`ReaderFixtures.LocalCSimpDef.add_eq_fast\` states \`@VerifiedExternTests.Accept.add = @ReaderFixtures.LocalCSimpDef.fast\`" $F.LocalCSimpDef
expect "\`Lake.VerifiedExternFixture.unverified\` has the extern entry \`vx_unverified_lake\`, in a verified prefix" Lake.VerifiedExternFixture
expect "was built with the compiler \`clang\`, below the required level \`lvcc\`" --min-level lvcc VerifiedExternTests.Attr
# The level is a minimum: `lvcc` bindings (Accept.lv, the macro's md) meet `clang`, and the fixed
# backend's binding (Accept.fx) has no level.
if ! out=$(read --min-level clang VerifiedExternTests.Attr 2>&1); then
  echo "reader-fixtures: --min-level clang rejected VerifiedExternTests.Attr:" >&2
  printf '%s\n' "$out" >&2; fails=$((fails + 1))
fi
[ "$fails" -eq 0 ] || { echo "reader-fixtures: $fails failures" >&2; exit 1; }
echo "reader-fixtures: ok"
