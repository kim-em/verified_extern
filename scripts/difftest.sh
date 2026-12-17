#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The scalar difftest (core/VerifiedExtern/DifftestGen.lean) agrees on every scalar binding of the
# tests, skipping the two that are not scalar, and reports the wrong binding in
# core/tests/DifftestFixtures/Wrong.lean; the test reader accepts the fixtures' externs, which the
# semantic audit allows (`--prefix vx_`). Run after `lake build verified_extern_difftest_test
# verified_extern_difftest_wrong verified_extern_read_test` in core/.
set -eu
cd "$(dirname "$0")/../core"
fails=0
fail() { echo "difftest: $1" >&2; fails=$((fails + 1)); }
if ! out=$(lake env .lake/build/bin/verified_extern_read_test DifftestFixtures.Scalars DifftestFixtures.Wrong 2>&1); then
  printf '%s\n' "$out" >&2; fail "the test reader rejected the difftest fixtures"
fi
printf '%s\n' "$out" | grep -qxF "verified_extern_read: 7 externs checked" || fail "expected 7 fixture externs checked"
if out=$(.lake/build/bin/verified_extern_difftest_test 2>&1); then rc=0; else rc=$?; fi
printf '%s\n' "$out"
[ "$rc" = 0 ] || fail "verified_extern_difftest_test exited with $rc"
printf '%s\n' "$out" | grep -qxF "verified_extern_difftest: 17 bindings, 0 with disagreements" ||
  fail "expected 17 bindings, 0 with disagreements"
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
