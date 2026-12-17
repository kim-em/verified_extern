#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# Writes mix.normalised.s: mix.s (lean-cc's output) with the four rewrites that make it pass
# `include_asm` and asm_extern's profile at asm_extern d071f4c (STATUS.md, *Milestone 0*).
# This is NOT lean-cc's output; it measures what stands between lean-cc's output and
# asm_extern, and nothing is bound to it.
#   1. `.section .text,"ax",@progbits` becomes `.text`;
#   2. the anchor label `__vcc_text.*` and its `.size` are dropped;
#   3. lean-cc's unit record (`.section .note.vcc.unit` to the end) is dropped;
#   4. `lea L(%rip), %r11; jmp *%r11` becomes `jmp L`, and
#      `lea d(%rsp), %rcx; movq %rax, (%rcx)` becomes `movq %rax, d(%rsp)`.
# Each stage writes a per-run temporary file, so that a failure of either stops the script before
# the fixture is replaced, and concurrent runs do not share files; the fixture is replaced by an
# atomic rename.
set -eu
cd "$(dirname "$0")"
test -r mix.s
t1=$(mktemp mix.normalised.s.XXXXXX)
t2=$(mktemp mix.normalised.s.XXXXXX)
trap 'rm -f "$t1" "$t2"' EXIT
sed -e 's/^\t\.section \.text,"ax",@progbits$/\t.text/' \
    -e '/^__vcc_text\./d' -e '/^\t\.size __vcc_text\./d' \
    -e '/^\t\.section \.note\.vcc\.unit/,$d' mix.s > "$t1"
sed -e '/^\tlea [^(]*(%rip), %r11$/{N;s/^\tlea \([^(]*\)(%rip), %r11\n\tjmp \*%r11$/\tjmp \1/;}' \
      -e '/^\tlea [0-9]*(%rsp), %rcx$/{N;s/^\tlea \([0-9]*\)(%rsp), %rcx\n\tmovq %rax, (%rcx)$/\tmovq %rax, \1(%rsp)/;}' \
  "$t1" > "$t2"
chmod 644 "$t2"
mv "$t2" mix.normalised.s
