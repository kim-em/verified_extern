#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The reader accepts the tests' externs and rejects each fixture in core/tests/ReaderFixtures with
# the expected message. Run after `lake build verified_extern_read VerifiedExternTests
# ReaderFixtures` in core/.
set -eu
cd "$(dirname "$0")/../core"
read() { lake env .lake/build/bin/verified_extern_read --backend VerifiedExternTests.test -- "$@"; }
read VerifiedExternTests.Attr
fails=0
expect() {
  want=$1; shift
  if out=$(read "$@" 2>&1); then
    echo "reader-fixtures: $* was accepted" >&2; fails=$((fails + 1)); return
  fi
  if ! printf '%s\n' "$out" | grep -qF -- "$want"; then
    echo "reader-fixtures: $* was rejected, but not with \`$want\`:" >&2
    printf '%s\n' "$out" >&2; fails=$((fails + 1)); return
  fi
  echo "reader-fixtures: $*: rejected as expected"
}
F=ReaderFixtures
expect "is registered as the extern \`vx_fault_symbol\`, but its manifest records \`vx_fault_symbol_other\`" $F.FaultSymbol
expect "the final IR signature of \`ReaderFixtures.FaultSignature.f\` is \`(UInt64, owned) → UInt64\`, but its manifest records \`(UInt64, borrowed) → UInt64\`" $F.FaultSignature
expect "records the C prototype \`void uint64_t vx_fault_cPrototype(uint64_t);\`" $F.FaultCPrototype
expect "records the module \`Other.Module\`" $F.FaultModule
expect "records the declaration \`ReaderFixtures.FaultDecl.f.other\`" $F.FaultDecl
expect "is not defined as its recorded prototype \`ReaderFixtures.FaultPrototype.f.prototype.other\`" $F.FaultPrototype
expect "the spec \`trivial\` of \`ReaderFixtures.FaultSpec.f\` does not mention" $F.FaultSpec
expect "records the backend \`Other.backend\`" $F.FaultBackend
expect "is replaced by the \`@[csimp]\` lemma \`ReaderFixtures.LaterCSimp.add_eq_fast\`" VerifiedExternTests.Attr $F.LaterCSimp
expect "\`ReaderFixtures.ExportClash.clash\` also binds the verified symbol \`vx_add\`" VerifiedExternTests.Attr $F.ExportClash
expect "the symbol \`vx_dup\` is bound to both" $F.DupA $F.DupB
[ "$fails" -eq 0 ] || { echo "reader-fixtures: $fails failures" >&2; exit 1; }
