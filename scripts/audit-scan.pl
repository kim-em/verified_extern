# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The textual pre-check of one Lean source (scripts/audit.sh): `perl audit-scan.pl <file>` (Perl reads
# no options after the script's name, so a file name may begin with `-`).
# Comments and the contents of string and character literals (raw strings included) become
# spaces, except the code inside `{…}` in a string, which may be an interpolation; `«x»` becomes
# `x`. Then the forbidden constructs are matched. Exit status: 0 clean, 1 a construct, 2 an error.
use strict; use warnings;
my $f = $ARGV[0];
-d $f and exit 2;
open(my $h, "<:encoding(UTF-8)", $f) or exit 2;
local $/; my $s = <$h>;
defined $s or exit 2;
close $h or exit 2;
my $n = length $s; my $i = 0; my $out = "";
my $blank = sub { my $t = shift; $t =~ s/[^\n]/ /g; $t };
while ($i < $n) {
  my $c = substr($s, $i, 1); my $two = substr($s, $i, 2);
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
  if ($c eq "\"") {                         # string, keeping `{…}`
    my $j = $i + 1; my $t = " ";
    while ($j < $n) {
      my $d = substr($s, $j, 1);
      if ($d eq "\\") { $t .= $blank->(substr($s, $j, 2)); $j += 2; next; }
      if ($d eq "\"") { $t .= " "; $j++; last; }
      if ($d eq "{") {
        my $k = index($s, "}", $j); my $q = index($s, "\"", $j);
        if ($k >= 0 && ($q < 0 || $k < $q)) { $t .= substr($s, $j, $k + 1 - $j); $j = $k + 1; next; }
      }
      $t .= ($d eq "\n" ? "\n" : " "); $j++;
    }
    $out .= $t; $i = $j; next;
  }
  if ($c eq "'" && ($i == 0 || substr($s, $i - 1, 1) !~ /[\w.']/) && substr($s, $i, 4) =~ /^'(?:\\.|[^\\'])'/) {   # character literal
    $out .= $blank->($&); $i += length $&; next;
  }
  if ($c eq "\x{AB}") {                     # «x» is the identifier x
    my $j = index($s, "\x{BB}", $i);
    if ($j > $i) { my $id = substr($s, $i + 1, $j - $i - 1); $out .= " " . $id . " "; $i = $j + 1; next; }
  }
  $out .= $c; $i++;
}
my $bad = 0;
my @pats = (
  qr/\bsorry\b/, qr/\badmit\b/, qr/\baxiom\b/,
  qr/@\[[^\]]*\b(?:extern|implemented_by)\b/s,
  qr/\battribute\s*\[[^\]]*\b(?:extern|implemented_by)\b/s,
  qr/\bnative_decide\b/, qr/\bnative\b/,
  qr/\bofReduceBool\b/, qr/\bofReduceNat\b/, qr/\btrustCompiler\b/);
binmode STDOUT, ":encoding(UTF-8)";
for my $p (@pats) {
  while ($out =~ /$p/g) {
    my $line = 1 + (substr($out, 0, $-[0]) =~ tr/\n//);
    print "$f:$line: forbidden: $&\n"; $bad = 1;
  }
}
exit $bad;
