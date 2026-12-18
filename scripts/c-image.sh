#!/usr/bin/env bash
# Copyright (c) 2026 Lean FRO, LLC.
# Released under the Apache License 2.0; see LICENSE and NOTICE.
#
# The C backend's image check and replay (c/lakefile.lean, PLAN.md *Merged image check and
# replay*), milestone 1 at the `clang` level, on lean-c-frontend's units and the statement
# stand-in (decision 9 a), with milestone 1b's `lvcc` units in a mixed image. Run in c/ after `scripts/lean-cc-pin.sh` and
# `lake build verified_extern_c_read verified_extern_c_units verified_extern_c_imagecheck
# verified_extern_c_replay c_examples_demo c_examples_difftest c_examples_unreferenced
# c_examples_postponed`.
# - `c_examples_demo`, `c_examples_difftest`, `c_examples_unreferenced` and `c_examples_postponed`
#   (whose root's code generation Lake postpones to `leanir`) are image-checked and replay-checked,
#   and each checked image runs with exit status 0 (the difftest with no disagreement, six bindings
#   of which two, `Examples.Mix` and `Examples.Rotl`, are `lvcc` units in the same image; its record
#   names each unit's compiler, and the `lvcc` units' AST records); the
#   checked link has `BIND_NOW`, and keeps the section of `vx_xorshift64`, which
#   `c_examples_unreferenced` never calls and Lake's own link (`--gc-sections`) drops.
# - Must fail, each with its message:
#   - a unit object changed after the facet compiled it: the checker, run again on the saved
#     request with the object replaced by a changed copy (in a scratch copy of the image check's
#     directory: nothing under `.lake/build` is written by hand);
#   - an image changed after the check: the replay of a scratch copy of the image record;
#   - a library with a C binding but without the `verified_extern.o` facet (`c_missing_facet`):
#     the link, before the linker runs (a throwaway build);
#   - a spec proved from a theorem the kernel never checked (`c_skip_kernel`): it passes the image
#     check, and the replay refuses it (a throwaway build);
#   - an artifact changed after the reader read it: the checker on a scratch request;
#   - a scratch request naming another toolchain, one whose caller object and recompilation are
#     both replaced by other matching bytes, and one without its `target`: the checker refuses
#     each, and publishes no image;
#   - a record whose bindings summary, or whose artifact list, disagrees with its inventory or
#     setup: the replay of a scratch record;
#   - a consumer link argument (`c_reject_link_args`), and an executable whose root is a library's
#     module (`c_ambiguous_root`): refused before the link (throwaway builds);
#   - for an `lvcc` unit, on a scratch copy of the difftest's request: an AST record changed after
#     the facet checked it; a tampered record whose new digest the facet record is edited to give
#     (lean-cc's own check refuses it); another unit's record for the object (a record that does not
#     match its object); a lean-cc other than the one that compiled the unit (with its own digest
#     in the request, or with the recorded one, so that only the file's digest differs); a facet record that
#     names `clang` for an `lvcc` binding (a compiler downgrade); a facet record whose unit digest
#     alone is changed; and `-rdynamic` with an `lvcc` unit.
# The attribute's and the facet's must-fail fixtures (among them a non-standard axiom, an
# override in a later module and a mismatched symbol) are scripts/c-backend.sh's.
# Exit status: 0 if every check passes, 1 otherwise.
set -euo pipefail
cd "$(dirname "$0")/../c"
fails=0
fail() { echo "c-image: $*" >&2; fails=$((fails + 1)); }
has() { printf '%s\n' "$1" | grep -F -- "$2" >/dev/null; }
tmp=$(mktemp -d /var/tmp/c-image.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
img() { echo ".lake/build/verified_extern/image/verified_extern_c/$1"; }

# The examples: image check, replay, and the checked image runs.
for exe in c_examples_demo c_examples_difftest c_examples_unreferenced c_examples_postponed; do
  if out=$(lake run verified_extern_imagecheck "$exe" 2>&1) && has "$out" "\`$exe\` is image-checked"; then
    echo "c-image: $exe: image-checked"
  else
    fail "$exe was not image-checked:"; printf '%s\n' "$out" >&2; continue
  fi
  if out=$(lake run verified_extern_replay --image "$exe" 2>&1) && has "$out" "\`$exe\` is replay-checked"; then
    echo "c-image: $exe: replay-checked"
  else
    fail "$exe was not replay-checked:"; printf '%s\n' "$out" >&2
  fi
  if out=$("$(img "$exe")/elf/$exe" 2>&1); then echo "c-image: the checked $exe exits with 0"
  else fail "the checked $exe failed:"; printf '%s\n' "$out" >&2; fi
  if [ "$exe" = c_examples_difftest ]; then
    has "$out" "verified_extern_difftest: 6 bindings, 0 with disagreements" ||
      fail "the checked c_examples_difftest did not report 6 bindings with 0 disagreements"
    rec="$(img "$exe")/image.json"
    if jq -e '[.units[] | select(.compiler == "lvcc") | .module] | sort == ["Examples.Mix", "Examples.Rotl"]' "$rec" >/dev/null &&
        jq -e '[.units[] | select(.compiler == "clang")] | length == 4' "$rec" >/dev/null &&
        jq -e '[.units[] | select(.compiler == "lvcc") | .unitSha256 | length] == [64, 64]' "$rec" >/dev/null; then
      echo "c-image: the checked c_examples_difftest is mixed: 4 clang units and 2 lvcc units, with their AST records"
    else
      fail "the image record of c_examples_difftest does not list 4 clang and 2 lvcc units with their records"
    fi
  fi
  readelf -d "$(img "$exe")/elf/$exe" | grep -E '\(FLAGS\) +BIND_NOW' >/dev/null ||
    fail "the checked $exe is not linked with -z now"
done
# The checked link keeps a verified section that nothing references; Lake's own link drops it.
if ! lakesyms=$(nm .lake/build/bin/c_examples_unreferenced); then
  fail "nm cannot read Lake's own c_examples_unreferenced"
elif printf '%s\n' "$lakesyms" | grep -E ' vx_xorshift64$' >/dev/null; then
  fail "Lake's own link of c_examples_unreferenced kept vx_xorshift64, so this test shows nothing"
fi
if checkedsyms=$(nm "$(img c_examples_unreferenced)/elf/c_examples_unreferenced") &&
    printf '%s\n' "$checkedsyms" | grep -E ' [tT] vx_xorshift64$' >/dev/null; then
  echo "c-image: the checked link keeps the unreferenced vx_xorshift64 (Lake's own link drops it)"
else
  fail "the checked c_examples_unreferenced does not define vx_xorshift64"
fi

# A scratch copy of the demo's image check: its request, with every path under its directory
# moved to the copy. The checker accepts it again, and the replay accepts the copy's record.
d=$(img c_examples_demo)
abs=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["dir"])' "$d/request.json")
checker=.lake/build/bin/verified_extern_c_imagecheck
cp -r "$d" "$tmp/demo"
rm -f "$tmp/demo/image.json" "$tmp/demo/replay.json"
sed "s|$abs/|$tmp/demo/|g; s|\"$abs\"|\"$tmp/demo\"|g" "$d/request.json" > "$tmp/demo/request.json"
if out=$("$checker" "$tmp/demo/request.json" 2>&1); then echo "c-image: the checker accepts the copied request"
else fail "the checker refused the copied request:"; printf '%s\n' "$out" >&2; fi
if out=$(lake run verified_extern_replay --image c_examples_demo --record "$tmp/demo/image.json" 2>&1) &&
    has "$out" "\`c_examples_demo\` is replay-checked"; then
  echo "c-image: the replay accepts the copied image record"
else
  fail "the replay refused the copied image record:"; printf '%s\n' "$out" >&2
fi

# MUST FAIL: the image changed after the check.
cp "$tmp/demo/elf/c_examples_demo" "$tmp/demo.orig"
printf 'x' >> "$tmp/demo/elf/c_examples_demo"
want="the checked image $tmp/demo/elf/c_examples_demo no longer has the SHA-256 its image record lists"
if out=$(lake run verified_extern_replay --image c_examples_demo --record "$tmp/demo/image.json" 2>&1); then
  fail "the replay accepted a changed image"
elif has "$out" "$want"; then echo "c-image: a changed image: the replay refuses it"
else fail "the replay refused a changed image, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
[ ! -e "$tmp/demo/replay.json" ] || fail "the refused replay left replay.json"
cp "$tmp/demo.orig" "$tmp/demo/elf/c_examples_demo"

# MUST FAIL: a unit object changed after the facet compiled it (a changed copy in its place).
o=$(grep -o '"[^"]*/Examples\.Fnv1a/[0-9a-f-]*/verified_extern\.o"' "$tmp/demo/request.json" | head -n 1 | tr -d '"')
cp "$o" "$tmp/fnv1a.o"
printf '\0' >> "$tmp/fnv1a.o"
sed "s|\"$o\"|\"$tmp/fnv1a.o\"|" "$tmp/demo/request.json" > "$tmp/tampered.json"
want="the unit object $tmp/fnv1a.o of \`Examples.Fnv1a\` does not have the SHA-256 its facet recorded"
if out=$("$checker" "$tmp/tampered.json" 2>&1); then fail "the checker accepted a changed unit object"
elif has "$out" "$want"; then echo "c-image: a changed unit object: the image check refuses it"
else fail "the checker refused a changed unit object, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
[ ! -e "$tmp/demo/image.json" ] || fail "the refused image check left image.json"

# MUST FAIL: an artifact changed after the reader read it (the checker on a request whose setup
# names a changed copy of `Examples.Fnv1a`'s `.olean`, with the setup's new digest but the
# artifact's digest from before the reader).
python3 -I - "$tmp/demo/request.json" "$tmp/artifact.json" "$tmp" <<'PY'
import hashlib, json, shutil, sys
req = json.load(open(sys.argv[1]))
tmp = sys.argv[3]
art = next(a for a in req["artifacts"] if a["module"] == "Examples.Fnv1a" and a["path"].endswith(".olean"))
copy = tmp + "/fnv1a.olean"
shutil.copyfile(art["path"], copy)
open(copy, "ab").write(b"\0")
setup = json.load(open(req["setup"]))
setup["importArts"]["Examples.Fnv1a"][0][0] = copy
new_setup = tmp + "/artifact-setup.json"
json.dump(setup, open(new_setup, "w"))
req["setup"] = new_setup
req["setupSha256"] = hashlib.sha256(open(new_setup, "rb").read()).hexdigest()
art["path"] = copy
json.dump(req, open(sys.argv[2], "w"))
PY
want="the artifact $tmp/fnv1a.olean changed after the reader read it"
if out=$("$checker" "$tmp/artifact.json" 2>&1); then fail "the checker accepted a changed artifact"
elif has "$out" "$want"; then echo "c-image: a changed artifact: the image check refuses it"
else fail "the checker refused a changed artifact, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
[ ! -e "$tmp/demo/elf" ] || fail "the refused image check published its image"

# MUST FAIL the image check: scratch requests naming another toolchain, with a caller object and
# its recompilation both replaced by other matching bytes, and without a `target`.
reqedit() {
  python3 -I - "$tmp/demo/request.json" "$tmp/req-$1.json" "$1" "$tmp" <<'PY'
import json, shutil, sys
req, kind, tmp = json.load(open(sys.argv[1])), sys.argv[3], sys.argv[4]
if kind == "toolchain": req["toolchain"]["githash"] = "0" * 40
elif kind == "target": del req["target"]
else:
    c = req["callers"][0]
    for k in ["object", "recompiled"]:
        copy = f"{tmp}/caller-{k}.o"
        shutil.copyfile(c[k], copy)
        open(copy, "ab").write(b"\0")
        if k == "object": req["objects"] = [copy if o == c[k] else o for o in req["objects"]]
        c[k] = copy
json.dump(req, open(sys.argv[2], "w"))
PY
}
for spec in "toolchain:is not the one this checker was built with" \
    "caller:the checked recompilation $tmp/caller-recompiled.o of" \
    "target:property not found: target"; do
  kind=${spec%%:*}; want=${spec#*:}
  reqedit "$kind"
  mkdir -p "$tmp/demo/elf"; : > "$tmp/demo/elf/c_examples_demo"; : > "$tmp/demo/image.json"
  if out=$("$checker" "$tmp/req-$kind.json" 2>&1); then fail "the checker accepted a request with an edited $kind"
  elif has "$out" "$want"; then echo "c-image: a request with an edited $kind: the image check refuses it"
  else fail "the checker refused a request with an edited $kind, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
  [ ! -e "$tmp/demo/elf" ] && [ ! -e "$tmp/demo/image.json" ] ||
    fail "the refused image check (edited $kind) published an image or a record"
done

# MUST FAIL the replay: a record whose summary or artifacts disagree with its inventory and setup
# (fresh scratch records from the checker, each edited in one field).
"$checker" "$tmp/demo/request.json" >/dev/null 2>&1 || fail "the checker refused the copied request"
edit() {
  python3 -I - "$tmp/demo/image.json" "$2" "$1" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
if sys.argv[3] == "bindings": r["bindings"] = [b for b in r["bindings"] if b["module"] != "Examples.Fnv1a"]
else: r["artifacts"] = r["artifacts"][1:]
json.dump(r, open(sys.argv[2], "w"))
PY
}
for spec in "bindings:the record's bindings name the modules [Examples.SipHash], but its inventory has bindings in [Examples.Fnv1a, Examples.SipHash]" \
    "artifacts:the record's artifacts are not exactly those of its setup file"; do
  field=${spec%%:*}; want=${spec#*:}
  mkdir -p "$tmp/edit-$field"
  ln -sf "$tmp/demo/elf" "$tmp/edit-$field/elf"
  edit "$field" "$tmp/edit-$field/image.json"
  if out=$(lake run verified_extern_replay --image c_examples_demo --record "$tmp/edit-$field/image.json" 2>&1); then
    fail "the replay accepted a record with edited $field"
  elif has "$out" "$want"; then echo "c-image: a record with edited $field: the replay refuses it"
  else fail "the replay refused a record with edited $field, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
done

# MUST FAIL the image check, for `lvcc` units (milestone 1b): the checker on scratch requests of a
# copy of the difftest's image check, each with one unit's facet record (`unit.json`) replaced by an
# edited copy. Nothing under `.lake/build` is written.
d=$(img c_examples_difftest)
abs=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["dir"])' "$d/request.json")
cp -r "$d" "$tmp/difftest"
rm -f "$tmp/difftest/image.json" "$tmp/difftest/replay.json"
sed "s|$abs/|$tmp/difftest/|g; s|\"$abs\"|\"$tmp/difftest\"|g" "$d/request.json" > "$tmp/difftest/request.json"
if out=$("$checker" "$tmp/difftest/request.json" 2>&1); then echo "c-image: the checker accepts the copied mixed request"
else fail "the checker refused the copied mixed request:"; printf '%s\n' "$out" >&2; fi
lvccedit() {
  python3 -I - "$tmp/difftest/request.json" "$tmp/lvcc-$1.json" "$1" "$tmp" <<'PY'
import hashlib, json, shutil, sys
req, kind, tmp = json.load(open(sys.argv[1])), sys.argv[3], sys.argv[4]
sha = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
def unit(m):
    u = next(u for u in req["units"] if u["module"] == m)
    return u, json.load(open(u["record"]))
u, rec = unit("Examples.Mix")
if kind == "changed" or kind == "tampered":
    # The AST record, with one hexadecimal digit of its object digest changed.
    r = open(rec["lvcc"]["record"]).read()
    d = json.loads(r)["object"]["sha256"]
    r = r.replace(d, ("1" if d[0] != "1" else "2") + d[1:], 1)
    copy = f"{tmp}/mix.vcc.json"
    open(copy, "w").write(r)
    rec["lvcc"]["record"] = copy
    if kind == "tampered": rec["lvcc"]["recordSha256"] = sha(copy)
elif kind == "mismatch":
    _, other = unit("Examples.Rotl")
    rec["lvcc"]["record"] = other["lvcc"]["record"]
    rec["lvcc"]["recordSha256"] = other["lvcc"]["recordSha256"]
elif kind == "downgrade":
    rec["compiler"] = "clang"
elif kind == "unitsha":
    # Only the unit digest the facet recorded: the object and its AST record are untouched.
    d = rec["lvcc"]["unitSha256"]
    rec["lvcc"]["unitSha256"] = ("1" if d[0] != "1" else "2") + d[1:]
elif kind == "rdynamic":
    req["exeOnlyLinkArgs"] = ["-rdynamic"]
elif kind == "leancc":
    # Only the digest the request claims: the pinned lean-cc itself, unchanged on disk.
    d = req["leanCc"]["sha256"]
    req["leanCc"]["sha256"] = ("1" if d[0] != "1" else "2") + d[1:]
elif kind == "leanccbytes":
    # Only the file on disk: a changed copy, under the digest the facet recorded.
    copy = f"{tmp}/lean-cc"
    shutil.copyfile(req["leanCc"]["path"], copy)
    open(copy, "ab").write(b"\0")
    req["leanCc"]["path"] = copy
recFile = f"{tmp}/unit-{kind}.json"
json.dump(rec, open(recFile, "w"))
u["record"] = recFile
json.dump(req, open(sys.argv[2], "w"))
PY
}
for spec in "changed:the AST record $tmp/mix.vcc.json of \`Examples.Mix\` does not have the SHA-256 its facet recorded" \
    "tampered:lean-cc refuses the AST record $tmp/mix.vcc.json for the unit object" \
    "mismatch:lean-cc refuses the AST record" \
    "leancc:is not the one that compiled the unit of \`Examples.Mix\` (its facet" \
    "leanccbytes:the lean-cc $tmp/lean-cc is not the one that compiled the unit of \`Examples.Mix\`" \
    "unitsha:lean-cc's check of the AST record of \`Examples.Mix\` does not print the unit digest its facet recorded" \
    "downgrade:the manifest of \`Examples.Mix.mix\` selects the compiler \`lvcc\`, but the facet compiled the unit of \`Examples.Mix\` with \`clang\`" \
    "rdynamic:the link exports its symbols (\`-rdynamic\`, for \`supportInterpreter\`), but the unit of \`Examples.Mix\` is compiled by lean-cc"; do
  kind=${spec%%:*}; want=${spec#*:}
  lvccedit "$kind"
  if out=$("$checker" "$tmp/lvcc-$kind.json" 2>&1); then fail "the checker accepted an lvcc unit with a $kind record"
  elif has "$out" "$want"; then echo "c-image: an lvcc unit ($kind): the image check refuses it"
  else fail "the checker refused an lvcc unit ($kind), but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
  [ ! -e "$tmp/difftest/elf" ] && [ ! -e "$tmp/difftest/image.json" ] ||
    fail "the refused image check ($kind) published an image or a record"
done

# MUST FAIL the image check: a consumer link argument (`-Wl,--wrap=vx_fnv1a_word`), and an
# executable whose root is a library's module. Throwaway builds.
want="verified_extern: \`c_reject_link_args\` links with the arguments [-Wl,--wrap=vx_fnv1a_word]"
if out=$(LAKE_ARTIFACT_CACHE=false lake run verified_extern_imagecheck c_reject_link_args 2>&1); then
  fail "c_reject_link_args was image-checked"
elif has "$out" "$want"; then echo "c-image: a consumer link argument: refused"
else fail "c_reject_link_args was refused, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
want="verified_extern: the module \`Ambiguous.Root\` of package \`verified_extern_c\` is the root of the executables [c_ambiguous_root] and a module of the libraries [CAmbiguousRoot]"
if out=$(LAKE_ARTIFACT_CACHE=false lake build c_ambiguous_root 2>&1); then fail "c_ambiguous_root linked"
elif has "$out" "$want"; then echo "c-image: an executable root that is a library's module: refused"
else fail "c_ambiguous_root failed, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi

# MUST FAIL: the missing facet, a throwaway build.
want="verified_extern: \`Missing.Binding\` has C bindings (\`vx_missing_quadruple\`), but the library \`CMissingFacet\` (package \`verified_extern_c\`) does not compile their units: its \`nativeFacets\` do not include the facet \`verified_extern.o\`, so the executable \`c_missing_facet\` would not link their C code"
if out=$(LAKE_ARTIFACT_CACHE=false lake build c_missing_facet 2>&1); then fail "c_missing_facet linked"
elif has "$out" "$want" && has "$out" '#[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]'; then
  echo "c-image: a missing facet: refused before the link, with the lakefile lines"
else fail "c_missing_facet failed, but not with the missing-facet diagnosis:"; printf '%s\n' "$out" >&2; fi

# MUST FAIL the replay: a spec proved from a theorem the kernel never checked, a throwaway build.
if out=$(LAKE_ARTIFACT_CACHE=false lake run verified_extern_imagecheck c_skip_kernel 2>&1) &&
    has "$out" "\`c_skip_kernel\` is image-checked"; then
  echo "c-image: c_skip_kernel: image-checked (nothing before the replay sees the unchecked proof)"
else
  fail "c_skip_kernel was not image-checked:"; printf '%s\n' "$out" >&2
fi
want="verified_extern_replay: SkipKernel.Binding: the kernel rejected a declaration in the closure of the bindings of \`SkipKernel.Binding\`: while replaying declaration 'SkipKernel.bogus'"
if out=$(LAKE_ARTIFACT_CACHE=false lake run verified_extern_replay --image c_skip_kernel 2>&1); then
  fail "the replay accepted c_skip_kernel"
elif has "$out" "$want"; then echo "c-image: c_skip_kernel: the replay refuses SkipKernel.bogus"
else fail "the replay refused c_skip_kernel, but not with \`$want\`:"; printf '%s\n' "$out" >&2; fi
[ ! -e "$(img c_skip_kernel)/replay.json" ] || fail "the refused replay of c_skip_kernel left replay.json"

if [ "$fails" -ne 0 ]; then echo "c-image: $fails check(s) failed" >&2; exit 1; fi
echo "c-image: ok"
