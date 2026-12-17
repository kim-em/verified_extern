#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The scalar difftest (core/VerifiedExtern/DifftestGen.lean) agrees on every scalar binding of the
# tests, skipping the two that are not scalar, and reports the wrong binding in
# core/tests/DifftestFixtures/Wrong.lean; it refuses the fixtures in core/tests/DifftestReject; and
# the test reader accepts the fixtures' externs and both mains, where the semantic audit allows
# `vx_` externs. Run after `lake build verified_extern_difftest_test
# verified_extern_difftest_wrong verified_extern_read_test` in core/.
set -eu
cd "$(dirname "$0")/../core"
fails=0
fail() { echo "difftest: $1" >&2; fails=$((fails + 1)); }
if ! out=$(lake env .lake/build/bin/verified_extern_read_test DifftestFixtures.Scalars DifftestFixtures.Wrong 2>&1); then
  printf '%s\n' "$out" >&2; fail "the test reader rejected the difftest fixtures"
fi
printf '%s\n' "$out" | grep -qxF "verified_extern_read: 12 externs checked" || fail "expected 12 fixture externs checked"
for m in DifftestMain DifftestWrongMain; do
  out=$(lake env .lake/build/bin/verified_extern_read_test "$m" 2>&1) ||
    { printf '%s\n' "$out" >&2; fail "the test reader rejected $m"; }
done
# impls.c defines each symbol with EmitC's declaration of it: compiled after those declarations,
# a definition of another type is an error, and so is one with no declaration
# (`-Wmissing-prototypes`).
# (Built here, since a build restored from Lake's artifact cache need not have written them.)
mods=$(cd tests && find VerifiedExternTests DifftestFixtures -name '*.lean' | grep -vx 'VerifiedExternTests/Reject.lean' | sed 's/\.lean$//; s#/#.#g')
lake build $(for m in $mods; do printf '+%s:c ' "$m"; done) >/dev/null || fail "cannot build the tests' C"
t=$(mktemp -d "${TMPDIR:-/var/tmp}/vx-difftest.XXXXXX")
cat .lake/build/ir/VerifiedExternTests/*.c .lake/build/ir/DifftestFixtures/*.c |
  grep -E '^[a-z_0-9]+[ *]+vx_[A-Za-z0-9_]+\(.*\);$' | sort -u > "$t/decls.h"
n=$(wc -l < "$t/decls.h")
[ "$n" -ge 20 ] || fail "expected EmitC declarations of the impls.c symbols, found $n"
{ echo '#include <lean/lean.h>'; cat "$t/decls.h"; } > "$t/pre.h"
lake env leanc -fsyntax-only -Wall -Wmissing-prototypes -Werror -include "$t/pre.h" tests/difftest/impls.c ||
  fail "tests/difftest/impls.c disagrees with EmitC's declarations"
rm -rf "$t"
reject() {
  t=$(mktemp -d "${TMPDIR:-/var/tmp}/vx-difftest.XXXXXX")
  if out=$(TMPDIR=$t lake env lean "tests/DifftestReject/$1.lean" 2>&1); then rc=0; else rc=$?; fi
  rm -rf "$t"
  [ "$rc" != 0 ] || fail "tests/DifftestReject/$1.lean was accepted"
  printf '%s\n' "$out" | grep -qF "$2" || { printf '%s\n' "$out" >&2; fail "tests/DifftestReject/$1.lean: expected \"$2\""; }
}
reject Csimp "the \`@[csimp]\` lemma \`wrong_eq\` replaces the binding \`DifftestFixtures.Wrong.wrong\`"
reject CsimpProto "the \`@[csimp]\` lemma \`proto_eq\` replaces the prototype \`DifftestFixtures.Wrong.wrong.prototype\`"
reject Local "the binding \`here\` is declared in this file"
reject Module "this file is a \`module\`"
if out=$(.lake/build/bin/verified_extern_difftest_test 2>&1); then rc=0; else rc=$?; fi
printf '%s\n' "$out"
[ "$rc" = 0 ] || fail "verified_extern_difftest_test exited with $rc"
printf '%s\n' "$out" | grep -qxF "verified_extern_difftest: 22 bindings, 0 with disagreements" ||
  fail "expected 22 bindings, 0 with disagreements"
for d in push mixed; do
  printf '%s\n' "$out" | grep -qE "^verified_extern_difftest: VerifiedExternTests\.Accept\.$d: skipped " ||
    fail "VerifiedExternTests.Accept.$d was not skipped"
done
if out=$(.lake/build/bin/verified_extern_difftest_wrong 2>&1); then rc=0; else rc=$?; fi
printf '%s\n' "$out"
[ "$rc" = 1 ] || fail "verified_extern_difftest_wrong exited with $rc, not 1"
printf '%s\n' "$out" | grep -qxF "verified_extern_difftest: DifftestFixtures.Wrong.wrong: disagreement (1): the binding returned 4, the prototype 3" ||
  fail "the wrong binding's disagreement was not reported"
[ "$fails" = 0 ] || { echo "difftest: $fails failures" >&2; exit 1; }
echo "difftest: ok"
