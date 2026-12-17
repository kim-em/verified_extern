#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The forbidden-construct audit (PLAN.md, *Ground rules*): no `sorry`, `admit`, `axiom`,
# project `@[extern]`, `@[implemented_by]` or native evaluation in this repository's Lean sources.
# Axioms of theorems are checked by `#print axioms` under `#guard_msgs` in the builds.
# The exceptions are the must-fail fixtures of the attribute and the reader, which contain these on
# purpose. Each file is scanned whole, after its comments are replaced by spaces (nested block
# comments, docstrings and line comments), so that neither a line break nor a comment between
# tokens hides a construct; matches inside backticks (messages) are ignored. Any `native := …`
# option is refused, whatever its value is spelled as. Exit status: 0 clean, 1 a forbidden
# construct, 2 an error (a file that cannot be read, or `git ls-files` failing).
set -euo pipefail
cd "$(dirname "$0")/.."
exempt='^core/tests/VerifiedExternTests/Reject\.lean$|^core/tests/ReaderFixtures/'
list=$(mktemp)
trap 'rm -f "$list"' EXIT
if ! git ls-files -z --cached --others --exclude-standard -- '*.lean' > "$list"; then
  echo "audit: git ls-files failed" >&2; exit 2
fi
scan='
  my $f = $ARGV[0];
  -d $f and exit 2;
  open(my $h, "<", $f) or exit 2;
  local $/; my $s = <$h>;
  defined $s or exit 2;
  close $h or exit 2;
  # Comments become spaces of the same length (nested `/- -/`, and `--` to the end of the line,
  # outside string literals), so line numbers are kept.
  my $out = ""; my $depth = 0; my $instr = 0; my $i = 0; my $n = length $s;
  while ($i < $n) {
    my $two = substr($s, $i, 2); my $c = substr($s, $i, 1);
    if ($depth > 0) {
      if ($two eq "/-") { $depth++; $out .= "  "; $i += 2; next; }
      if ($two eq "-/") { $depth--; $out .= "  "; $i += 2; next; }
      $out .= ($c eq "\n" ? "\n" : " "); $i++; next;
    }
    if ($instr) {
      if ($c eq "\\") { $out .= substr($s, $i, 2); $i += 2; next; }
      if ($c eq "\"") { $instr = 0; }
      $out .= $c; $i++; next;
    }
    if ($c eq "\x27" && substr($s, $i, 4) =~ /^\x27(?:\\.|[^\\\x27])\x27/) {
      # A character literal (a quote, a backslash escape or one other character) is copied as it is.
      my $len = length $&; $out .= substr($s, $i, $len); $i += $len; next;
    }
    if ($c eq "\"") { $instr = 1; $out .= $c; $i++; next; }
    if ($two eq "/-") { $depth = 1; $out .= "  "; $i += 2; next; }
    if ($two eq "--") {
      while ($i < $n && substr($s, $i, 1) ne "\n") { $out .= " "; $i++; }
      next;
    }
    $out .= $c; $i++;
  }
  $s = $out;
  my $bad = 0;
  my @pats = (
    qr/\bsorry\b/, qr/\badmit\b/,
    qr/^[ \t]*(?:(?:private|protected|noncomputable|unsafe)\s+)*axiom\b/m,
    qr/(?<!`)@\[[^\]`]*\b(?:extern|implemented_by)\b/s,
    qr/(?<!`)\battribute\s*\[[^\]`]*\b(?:extern|implemented_by)\b/s,
    qr/native_decide/, qr/\+native\b/, qr/\bnative\s*:=/,
    qr/\bofReduceBool\b/, qr/\bofReduceNat\b/, qr/\bLean\.trustCompiler\b/);
  for my $p (@pats) {
    while ($s =~ /$p/g) {
      my $line = 1 + (substr($s, 0, $-[0]) =~ tr/\n//);
      print "$f:$line: forbidden: $&\n"; $bad = 1;
    }
  }
  exit $bad;'
n=0
bad=0
while IFS= read -r -d '' f; do
  case "$f" in */.lake/*) continue ;; esac
  if [[ "$f" =~ $exempt ]]; then continue; fi
  n=$((n + 1))
  set +e
  perl -e "$scan" -- "$f"
  rc=$?
  set -e
  case $rc in
    0) ;;
    1) bad=1 ;;
    *) echo "audit: cannot read $f" >&2; exit 2 ;;
  esac
done < "$list"
if [ "$bad" -ne 0 ]; then echo "audit: forbidden construct (above)" >&2; exit 1; fi
echo "audit: ok ($n files)"
