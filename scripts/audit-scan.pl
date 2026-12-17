# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The textual pre-check of one Lean source (scripts/audit.sh): `perl audit-scan.pl <file>` (Perl reads
# no options after the script's name, so a file name may begin with `-`).
# Comments and the contents of string and character literals (raw strings included) become
# spaces, except `{…}` in an interpolated string (after `s!`, `m!`, `throwError` and the like),
# which is lexed as code; `«x»` becomes `x`. Then the forbidden constructs are matched. Exit status: 0 clean, 1 a construct, 2 an error.
use strict; use warnings;
my $f = $ARGV[0];
-d $f and exit 2;
open(my $h, "<:encoding(UTF-8)", $f) or exit 2;
local $/; my $s = <$h>;
defined $s or exit 2;
close $h or exit 2;
my $n = length $s; my $i = 0;
my $blank = sub { my $t = shift; $t =~ s/[^\n]/ /g; $t };
# What precedes an interpolated string: `s!`, `m!`, `f!` (any `x!`), or a term that takes one
# (`throwError`, `logInfo`, … and their `…At ref` forms, whatever the term `ref` is, `trace[cls]`, `dbg_trace`). A string
# elsewhere is plain, and a brace in it is text.
my $interpolating = qr/(?:!|\b(?:throwError|logInfo|logWarning|logError|dbg_trace)|\b(?:throwErrorAt|logInfoAt|logWarningAt|logErrorAt)\b[^"\n]*|\btrace\[[^\]]*\])\s*\z/;
# Lex code from $i. With $stop, stop before the `}` that closes an interpolation `{…}`.
sub lex {
  my ($stop) = @_; my $out = ""; my $braces = 0;
  while ($i < $n) {
    my $c = substr($s, $i, 1); my $two = substr($s, $i, 2);
    if ($stop && $c eq "{") { $braces++; }
    if ($stop && $c eq "}") { return $out if $braces == 0; $braces--; }
    if ($two eq "/-") {                       # nested block comment
      my $d = 0; my $j = $i;
      while ($j < $n) {
        my $t = substr($s, $j, 2);
        if ($t eq "/-") { $d++; $j += 2; next; }
        if ($t eq "-/") { $d--; $j += 2; last if $d == 0; next; }
        $j++;
      }
      $out .= $blank->(substr($s, $i, $j - $i)); $i = $j; next;
    }
    if ($two eq "--") {                       # line comment
      my $j = index($s, "\n", $i); $j = $n if $j < 0;
      $out .= $blank->(substr($s, $i, $j - $i)); $i = $j; next;
    }
    if ($c eq "r" && ($i == 0 || substr($s, $i - 1, 1) !~ /[\w.']/)
        && substr($s, $i) =~ /^r(#*)"/) {     # raw string r#…"…"#…
      my $close = "\"" . $1; my $start = $i + 2 + length $1;
      my $j = index($s, $close, $start); $j = $n if $j < 0;
      my $end = $j < $n ? $j + length $close : $n;
      $out .= $blank->(substr($s, $i, $end - $i)); $i = $end; next;
    }
    if ($c eq "\"") {                         # string; `{…}` is code if it is interpolated
      my $interp = $out =~ $interpolating;
      $out .= " "; $i++;
      while ($i < $n) {
        my $d = substr($s, $i, 1);
        if ($d eq "\\") { $out .= $blank->(substr($s, $i, 2)); $i += 2; next; }
        if ($d eq "\"") { $out .= " "; $i++; last; }
        if ($interp && $d eq "{") {
          $i++; my $code = lex(1);
          $out .= "{" . $code; if ($i < $n) { $out .= "}"; $i++; }
          next;
        }
        $out .= ($d eq "\n" ? "\n" : " "); $i++;
      }
      next;
    }
    if ($c eq "'" && ($i == 0 || substr($s, $i - 1, 1) !~ /[\w.']/)
        && substr($s, $i, 4) =~ /^'(?:\\.|[^\\'])'/) {   # character literal
      $out .= $blank->($&); $i += length $&; next;
    }
    if ($c eq "\x{AB}") {                     # «x» is the identifier x
      my $j = index($s, "\x{BB}", $i);
      if ($j > $i) { $out .= " " . substr($s, $i + 1, $j - $i - 1) . " "; $i = $j + 1; next; }
    }
    $out .= $c; $i++;
  }
  return $out;
}
my $out = lex(0);
my $bad = 0;
my @pats = (
  qr/\bsorry\b/, qr/\badmit\b/, qr/\baxiom\b/,
  qr/@\[[^\]]*\b(?:extern|implemented_by)\b/s,
  qr/\battribute\s*\[[^\]]*\b(?:extern|implemented_by)\b/s,
  # Native evaluation: `native_decide`, and the `native` option (`+native`, `-native`,
  # `native := …`), not an unrelated name such as `Toolchain.native`.
  qr/\bnative_decide\b/, qr/[+\-]\s*native\b/, qr/(?<![.\w])native\s*:=/,
  qr/\bofReduceBool\b/, qr/\bofReduceNat\b/, qr/\btrustCompiler\b/);
binmode STDOUT, ":encoding(UTF-8)";
for my $p (@pats) {
  while ($out =~ /$p/g) {
    my $line = 1 + (substr($out, 0, $-[0]) =~ tr/\n//);
    print "$f:$line: forbidden: $&\n"; $bad = 1;
  }
}
exit $bad;
