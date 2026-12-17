#!/bin/sh
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# Every `C prototype:` that a test expects `#extern_info` to print (Sig.cPrototype) must be,
# verbatim, a line of a C file that Lean's compiler emitted for the tests: EmitC's own declaration
# of the extern (in the module that declares it, or one that calls it). Run after `lake build VerifiedExternTests` in core/.
set -eu
cd "$(dirname "$0")/../core"
n=0
for f in tests/VerifiedExternTests/*.lean; do
  grep -o 'C prototype: .*' "$f" | sed 's/^C prototype: //' | while IFS= read -r p; do
    if ! cat .lake/build/ir/VerifiedExternTests/*.c | grep -qxF "$p"; then
      echo "check-emitc-prototypes: \`$p\` (expected in $f) is not EmitC's declaration in any emitted C file" >&2
      exit 1
    fi
  done
  n=$((n + $(grep -c 'C prototype: ' "$f" || true)))
done
[ "$n" -gt 0 ] || { echo "check-emitc-prototypes: no prototypes found" >&2; exit 1; }
echo "check-emitc-prototypes: ok ($n prototypes)"
