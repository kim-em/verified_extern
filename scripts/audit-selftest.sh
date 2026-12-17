#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The audit, run on its own in a scratch Git repository (so concurrent runs share nothing), accepts
# clean Lean at an unusual file name (a leading dash, a space and a newline) and rejects each
# forbidden construct there with status 1, not a scan error.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/scripts"
cp "$here/audit.sh" "$here/audit-scan.pl" "$here/audit-exempt" "$tmp/scripts/"
# The scratch repository must not inherit the caller's (`GIT_DIR`, `GIT_INDEX_FILE`, …).
unset $(git rev-parse --local-env-vars)
git -C "$tmp" init -q
f="$tmp/"$'-c audit self\ntest.lean'
run() { set +e; "$tmp/scripts/audit.sh" >/dev/null 2>&1; local rc=$?; set -e; echo "$rc"; }
fails=0
clean=('def x := 1' $'/-- Rejects `@[extern]`, `sorry` and `axiom`. -/\ndef x := 1'
  '-- sorry, axiom y : False, attribute [extern "a"] x' 'def s := "a -- b"' $'def c := \'"\'\ndef d := 2'
  "def x' := 1" 'def m := "never sorry here"' $'@[deprecated "use ] instead" (since := "2026-01-01")]\ndef y := 1'
  $'def r := r#"a " /- b"#\ndef z := 2' 'def nat := Nat.add' "def g (f' : Nat) := f'"
  'def text := "{native}"' 'def text := s!"{/- native -/ 1}"' 'def Toolchain.native := true' 'def t := s!"a {"b"} c"'
  $'def jsonOpen := "{"\ndef d := 2' $'def a := "{"\ndef m := "sorry is a word"')
for t in "${clean[@]}"; do
  printf '%s\n' "$t" > "$f"
  rc=$(run); if [ "$rc" -ne 0 ]; then echo "audit-selftest: status $rc, not 0, for clean: $t" >&2; fails=1; fi
done
cases=('theorem x : True := sorry' 'theorem x : True := by admit' 'axiom y : False'
  'private axiom y : False' '/- c -/ axiom y : False' $'/- a /- nested -/ -/ axiom y : False'
  '@[inline, extern "lean_uint64_add"] def x := 1' '@[implemented_by g] def x := 1'
  $'@[inline,\n  extern "a"] def x := 1' 'attribute [extern "a"] x' $'attribute [\n  extern "a"] x'
  'attribute /- FFI -/ [extern "a"] x' 'attribute [implemented_by g] x'
  'example : 1 = 1 := by native_decide' 'example : 1 = 1 := by decide +native'
  'example : 1 = 1 := by decide (native := true)' 'example : 1 = 1 := by decide (native := Bool.true)'
  $'def c := \'"\'\ntheorem x : True := sorry' 'public axiom y : False' 'set_option pp.all true in axiom y : False'
  'example : 1 = 1 := by decide +«native»' $'@[deprecated "]" (since := "2026-01-01"), extern "a"] def x := 1'
  $'def r := r#"a " /- b"#\ntheorem x : True := sorry' 'def m := s!"{sorry}"' 'theorem x : True := «sorry»'
  'example : 1 = 1 := by decide (config := { native := true })' 'example : 1 = 1 := by decide -native'
  $'def m := s!"{1 /- -/}"\ntheorem x : True := sorry' $'def jsonOpen := "{"\ntheorem x : True := sorry'
  'def e : MetaM Unit := throwError "bad {sorry}"'
  'def e : MetaM Unit := throwErrorAt (← getRef) "bad {sorry}"')
for t in "${cases[@]}"; do
  printf '%s\n' "$t" > "$f"
  rc=$(run); if [ "$rc" -ne 1 ]; then echo "audit-selftest: status $rc, not 1, for: $t" >&2; fails=1; fi
done
# A source that cannot be read (here a symbolic link to a directory) is a scan error, status 2.
rm -f "$f"; ln -s "$tmp/scripts" "$tmp/dir.lean"
rc=$(run); if [ "$rc" -ne 2 ]; then echo "audit-selftest: status $rc, not 2, for a directory" >&2; fails=1; fi
[ "$fails" -eq 0 ] && echo "audit-selftest: ok"
