/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExternCTools.Common
import LeanCFrontendEmbed

/-!
# `verified_extern_c_units --setup <setup.json> [--all | --lean-file <F>] <module> <out.json>`

A module's C units. Run by the `verified_extern.o` facet, after the reader
(`verified_extern_c_read`) has accepted the module, with `--lean-file` (the module's source); with
`--all`, by the image check on an executable's root, for the bindings of every module it imports
(the image's inventory). It imports the module from the exact artifacts Lake fetched (`--setup`,
`importExact`), and writes, for each C binding whose manifest the module itself holds (with
`--all`, any module of the environment), its module, declaration, symbol, C prototype and spec,
with a hash of the spec's statement (`Expr.hash`, which the replay compares), and its C unit: its
constant in core's name encoding, its logical name, its manifest and its identity hash
(`UnitRecord.hash`). Each binding is first checked again here with the reader's own check and the
C validator (`checkOne`, `cValidator`), so that everything written comes from a binding the reader
accepts, in this very environment.

With `--lean-file`, it also checks each unit against lean-c-frontend's pinned environment
(`checkUnit`), with the frontend's own code, at the commit this package requires (this file is not
a `module`, so it can import the frontend), and writes what the facet compiles: the unit's bytes
(`Included.source`), the directory its quoted includes search, the manifest's search list with the
real directory of each root, its macros, and every file the record pins with its SHA-256.
-/

open Lean VerifiedExtern VerifiedExtern.Reader VerifiedExternC

namespace VerifiedExternC.Units


/-- The C dialect of the `clang` level (`pinnedFlags` in `c/lakefile.lean`, #18): a manifest must
give it. -/
def pinnedDialect : String := "gnu17"

/-- The target of the C backend's objects. -/
def pinnedTarget : String := "x86_64-linux"

/-- The expected record of `u`, checked in beside its manifest `manifest`, and whether `u` is a
primary file (`include_c`, `M.records/`) or an inline unit (`inline_c`, `M.inline-records/`): the
one of the two expected records whose literal is the unit's record exactly. -/
def expectedRecord (l : LeanCFrontend.Pinned.Loaded) (manifest : String) (u : UnitRecord) :
    ExceptT String IO (LeanCFrontend.Pinned.Record × Bool × String) := do
  let src := l.manifest.source ++ "/"
  let candidates := (if u.main.startsWith src then
      #[(LeanCFrontend.Pinned.recordPath manifest (u.main.drop src.length).toString, true)] else #[]) ++
    #[(LeanCFrontend.Pinned.inlineRecordPath manifest u.main, false)]
  let mut seen := #[]
  for (p, file) in candidates do
    unless ← System.FilePath.pathExists p do continue
    seen := seen.push p
    let r ← match LeanCFrontend.Pinned.Record.parse (← IO.FS.readFile p) with
      | .ok r => pure r
      | .error e => throw s!"the expected record {p} is not one: {e}"
    if toExpr r == u.record then return (r, file, p)
  if seen.isEmpty then
    throw s!"the unit `{u.const}` has no expected record beside its manifest {manifest} (looked \
      for {candidates.toList.map (·.1)}): run `lake exe lean-cfront-embed update` (or \
      `update-inline`), then rebuild the module"
  throw s!"the record of the unit `{u.const}` is not the expected record {seen.toList} checked in \
    beside its manifest {manifest}: the expected record changed after the module was elaborated, \
    so rebuild the module (with the library's `cRecords` target in its `extraDepTargets`, Lake does \
    that by itself; see the consumer setup in verified_extern's `c/lakefile.lean`)"

/-- `e` with every `let` marked dependent, as `include_c`'s freeze makes them: Lean's elaborator
marks the `let`s of a definition's value whose bodies do not use them definitionally as nondependent
(`nonDep`), a hint that changes neither the value nor its type. -/
partial def dependentLets (e : Expr) : Expr :=
  e.replace fun
    | .letE n t v b _ => some (.letE n (dependentLets t) (dependentLets v) (dependentLets b) false)
    | _ => none

/-- Where the expressions `a` and `b` first differ, for the message: the path of `let` bodies and
application arguments to the first subterm that differs, and its two heads. -/
partial def firstDifference (a b : Expr) (path : String := "value") : String :=
  match a, b with
  | .letE n t v e d, .letE n' t' v' e' d' =>
    if n != n' || d != d' then s!"{path}: the `let` of `{n}` (nonDep {d}), not `{n'}` (nonDep {d'})"
    else if t != t' then firstDifference t t' (path ++ ".letType")
    else if v != v' then firstDifference v v' (path ++ ".letValue")
    else firstDifference e e' (path ++ ".letBody")
  | .app .., .app .. =>
    let (f, xs) := (a.getAppFn, a.getAppArgs)
    let (g, ys) := (b.getAppFn, b.getAppArgs)
    if f != g || xs.size != ys.size then s!"{path}: `{f}` with {xs.size} arguments, not `{g}` with {ys.size}"
    else match (List.range xs.size).find? (fun i => xs[i]! != ys[i]!) with
      | some i => firstDifference xs[i]! ys[i]! s!"{path}.{f.constName?.getD `_}#{i}"
      | none => s!"{path}: equal arguments"
  | .mdata _ e, _ => firstDifference e b (path ++ ".mdata")
  | _, .mdata _ e => firstDifference a e (path ++ ".mdata'")
  | _, _ => s!"{path}: the frontend gives `{(toString a).take 120}`, the constant `{(toString b).take 120}`"

/-- The real disk path of the logical path `p` of `l`, or the frontend header it names. -/
def place (l : LeanCFrontend.Pinned.Loaded) (p : String) : ExceptT String IO (Lean.Json) := do
  match LeanCFrontend.Pinned.resolve l.manifest l.dirs p with
  | .error e => throw e
  | .ok (.frontend n) => return Json.mkObj [("frontend", n)]
  | .ok (.disk d) =>
    let real ← try pure (← IO.FS.realPath d).toString
      catch e => throw s!"cannot resolve `{p}` ({d}): {e}"
    return Json.mkObj [("disk", real)]

/-- Whether `n`, the name an `#include`, `#include_next` or `__has_include` looked for, is a plain
relative path: no empty, `.` or `..` component and no leading `/`. The frontend resolves a name in
its logical roots and clang on the disk; for such a name the two walk the same directories, while
for another (`no_such_dir/../stddef.h`) the frontend normalizes the name, which clang does not. -/
def plainName (n : String) : Bool :=
  !n.startsWith "/" && (n.splitOn "/").all fun c => !(c.isEmpty || c == "." || c == "..")

/-- The identifiers that clang evaluates itself in a conditional, and which the frontend's
predefined macros and its features header (`__has_builtin`, `__has_feature`, `__has_extension`,
`__building_module`) do not describe (`__DATE__`, `__TIME__` and `__TIMESTAMP__` are refused by the
facet's `-Wdate-time`): their answers may differ between the frontend and clang, so
neither the unit nor a header of one of its user roots may name them (`queryProblem?`; a system
root's headers are left to the checks after expansion, see `systemRoot`). `__has_include` and `__has_include_next`
are not among them: the record holds each of their queries, whose names must be plain
(`plainName`). -/
def clangOnlyIdentifier (id : String) : Bool :=
  (id.startsWith "__has_" && !["__has_builtin", "__has_feature", "__has_extension",
      "__has_include", "__has_include_next"].contains id) ||
    id.startsWith "__is_target_" || id.startsWith "__is_identifier" ||
    ["__COUNTER__", "__INCLUDE_LEVEL__", "__FILE_NAME__"].contains id

/-- The source `src` with its lines spliced as clang splices them (translation phase 2): a
backslash, then any spaces, tabs, vertical tabs and form feeds, then a newline, is removed (clang
warns about the whitespace only outside system headers). The lakefile's raw lexical scan splices
with the same definition, word for word (`spliceLines` in `c/lakefile.lean`; scripts/c-backend.sh
checks that they agree). -/
def spliceLines (src : String) : String := Id.run do
  let cs := src.toList.toArray
  let mut out := ""
  let mut i := 0
  while i < cs.size do
    let c := cs[i]!
    if c == '\\' then
      let mut j := i + 1
      while j < cs.size && (cs[j]! == ' ' || cs[j]! == '\t' || cs[j]! == '\x0b' ||
          cs[j]! == '\x0c') do
        j := j + 1
      if cs[j]? == some '\n' then
        i := j + 1
        continue
    out := out.push c
    i := i + 1
  return out

/-- The first identifier of `text` (after line splicing as clang splices, `spliceLines`; in
comments and literals too, so conservatively) that `clangOnlyIdentifier` refuses. -/
def queryProblem? (text : String) (also : Array String := #[]) : Option String := Id.run do
  let cs := (spliceLines text).toList.toArray
  let mut i := 0
  while i < cs.size do
    if cs[i]!.isAlpha || cs[i]! == '_' then
      let mut j := i
      while j < cs.size && (cs[j]!.isAlphanum || cs[j]! == '_') do j := j + 1
      let id := String.ofList (cs.extract i j).toList
      if clangOnlyIdentifier id || also.contains id then return some id
      i := j
    else if cs[i]!.isDigit then
      while i < cs.size && (cs[i]!.isAlphanum || cs[i]! == '_') do i := i + 1
    else i := i + 1
  return none

/-- Whether the logical path `p` is in a system root of the manifest `m` (`"system": true`, which
the toolchain's roots, the frontend's and the C library's machine root `usr` are): the root named by
its first component.

**Why a system header may name a clang-only query.** The raw-text scan
(`queryProblem?`) refuses the unit and the headers of its user roots that name a query clang
answers itself (`__has_attribute`, `__has_cpp_attribute`, `__is_target_*`, `__COUNTER__`, …), whose
answer may differ from lean-c-frontend's. For a header of a system root the facet relies instead on
what such an answer can change, all of which the facet checks after expansion:
- the tokens it leaves in the unit's translation unit, directly or through a macro the header
  defines and the unit (or a later header) expands: the expansion is in both preprocessed texts,
  which must be the same tokens, spellings included (`tokensProblem?`); a macro tested only in a
  later conditional (`#if`, `#ifdef`, `defined`) changes that conditional's tokens in turn, and a
  `#`-stringified one is a string literal of the texts;
- the files it reads (an `#include` or `#include_next` taken on one side only): clang's dependency
  list must be the record's reads, exactly (`readsProblem?` in the facet; `Reject.SysQueryRead`),
  and every `#include` and `__has_include` query is in the record;
- a pragma it emits: none but the inert ones may be in either text, and those are dropped from both;
  no `_Pragma` may be left;
- a diagnostic: an `#error` fails either side (the frontend then writes no record); a warning
  changes no token, and clang keeps quiet about one in a system header even under `-Werror`, but
  any warning of the frontend's preprocessing or elaboration is refused anyway (`checkUnit`: the
  frontend writes a record for a run that warns, and reports `#warning` in a system header too),
  so a branch that warns on the frontend's side only fails the facet;
- the predefined macros: clang's own, which a header might test, are the frontend's set exactly
  (`macrosProblem?`), so `hostOnly` names are checked there too.
A macro still defined at the end of the unit, and never expanded, changes nothing clang compiles:
clang compiles its preprocessed text (`-x cpp-output`), the text compared. So a query answered
otherwise in a system header either changes the compared tokens or the reads, and is refused, or
changes nothing that reaches the object. The unit's own files keep the raw-text scan as a second,
earlier check. -/
def systemRoot (m : LeanCFrontend.Pinned.Manifest) (p : String) : Bool :=
  match p.splitOn "/" with
  | r :: _ :: _ => m.roots.any fun root => root.name == r && root.system
  | _ => false

/-- The arguments of lean-c-frontend's own command line for a host clang (`ExternalCpp.cppArgs`,
its external preprocessor, docs/PREPROCESSING.md there) that set the macros: `-undef`, then `-D`
and `-U` for the frontend's standard and predefined macros against what the host keeps under
`-undef`, the host's own macros removed, then the manifest's `-D` and `-U`, and whether the
frontend's features header (`__has_builtin` and the like, as the frontend answers them) is
included. Probed with the toolchain's clang `cc` for the manifest's target, dialect, profile and
macros. So clang, with these arguments, preprocesses with the frontend's predefined macros, not its
own (`__OPTIMIZE__`, `__PIC__`, …). The host's own macros that clang keeps under `-undef` and
cannot undefine, being builtins (`__STDC_EMBED_FOUND__`, …), are not undefined but returned: no
file the unit reads may name them. -/
def frontendMacroArgs (m : LeanCFrontend.Pinned.Manifest) (cc : String) :
    ExceptT String IO (Array String × Array String) := do
  let opts : LeanCFrontend.Options := {
    target := m.target
    dialect := m.dialect
    profile := m.profile
    macros := m.macros
    elementwiseBuiltins := m.elementwiseBuiltins
    minimalMath := m.minimalMath
    hostCC := cc
    cpp := .external }
  let ceE ← (LeanCFrontend.ExternalCpp.probeChecked opts : IO _)
  let ce ← match ceE with
    | .ok c => pure c
    | .error d => throw s!"lean-c-frontend's probe of {cc} failed: {d.render}"
  unless ce.env.stdFlag == "-std=" ++ pinnedDialect do
    throw s!"lean-c-frontend probed {cc} with `{ce.env.stdFlag}`, not `-std={pinnedDialect}`"
  let args := LeanCFrontend.ExternalCpp.cppArgs ce.env opts "-"
  let hostOnly := ce.env.hostOnlyMacros
  let mut out := #[]
  let mut features := false
  let mut i := 0
  while i < args.size do
    let a := args[i]!
    if a == "-undef" then out := out.push a; i := i + 1
    else if a == "-D" || a == "-U" then
      out := out ++ #[a, args[i+1]?.getD ""]; i := i + 2
    else if a.startsWith "-U" && hostOnly.contains (a.drop 2).toString then i := i + 1
    else if a.startsWith "-D" || a.startsWith "-U" then out := out.push a; i := i + 1
    else if a == "-include" then
      let f := args[i+1]?.getD ""
      unless f.endsWith ("/" ++ LeanCFrontend.Headers.featuresName) do
        throw s!"lean-c-frontend's command line includes `{f}`, which the C backend does not know"
      features := true; i := i + 2
    else if a == "-isystem" || a == "-I" then i := i + 2
    else i := i + 1
  unless out.contains "-undef" && features do
    throw s!"lean-c-frontend's command line for {cc} has no `-undef` or no features header"
  return (out, hostOnly)

/-- The punctuators of C17 (6.4.6), longest first, for `ppLex`' maximal munch. -/
def punctuators : Array String :=
  #["%:%:", "...", "<<=", ">>=", "->", "++", "--", "<<", ">>", "<=", ">=", "==", "!=", "&&", "||",
    "*=", "/=", "%=", "+=", "-=", "&=", "^=", "|=", "##", "<:", ":>", "<%", "%>", "%:"]

/-- A preprocessing token of a preprocessed text (`ppLex`): a token with its spelling, or a pragma
(a `#pragma` line, which is how both clang and lean-c-frontend write a `_Pragma` too) with the
tokens of its text. -/
inductive PpTok where
  | tok (spelling : String)
  | pragma (toks : Array String)
  deriving BEq, Inhabited

/-- The preprocessing tokens of the preprocessed text `s` (C17 6.4, maximal munch), with their
spellings, in order, or why `s` has one that the comparison cannot read alike for both sides.
Whitespace and newlines separate tokens and are dropped, and so are line markers (a line
`# <digits> …`), which say where a token came from, not what it is. A `#pragma` line is one
`PpTok.pragma`. A character that starts no token is a token of its own, except for a universal
character name (`\u…`, `\U…`) or a character outside ASCII outside a literal: clang writes an
identifier's universal character names as the characters they name, and lean-c-frontend keeps
them as written, so the two would not compare, and an identifier made of such characters is not
one this lexer reads (`α` alone would lex as `int α` does); a unit's identifiers must be ASCII. -/
partial def ppLex (s : String) (lineStart₀ : Bool := true) : Except String (Array PpTok) := do
  let cs := s.toList.toArray
  let n := cs.size
  let mut out := #[]
  let mut i := 0
  let mut lineStart := lineStart₀
  let identStart (c : Char) := c.isAlpha || c == '_' || c == '$'
  let identChar (c : Char) := c.isAlphanum || c == '_' || c == '$'
  -- The literal that starts at `i` (at its quote), up to its closing quote.
  let literalEnd (i : Nat) : Nat := Id.run do
    let q := cs[i]!
    let mut j := i + 1
    while j < n && cs[j]! != q && cs[j]! != '\n' do j := j + (if cs[j]! == '\\' then 2 else 1)
    return min n (j + 1)
  while i < n do
    let c := cs[i]!
    if c == '\n' then lineStart := true; i := i + 1; continue
    if c == ' ' || c == '\t' || c == '\r' || c == '\x0b' || c == '\x0c' then i := i + 1; continue
    if lineStart && c == '#' then
      let mut k := i + 1
      while k < n && (cs[k]! == ' ' || cs[k]! == '\t') do k := k + 1
      let mut e := k
      while e < n && cs[e]! != '\n' do e := e + 1
      if k < n && cs[k]!.isDigit then i := e; continue
      let word := String.ofList (cs.extract k (min n (k + 6))).toList
      if word == "pragma" && (k + 6 ≥ n || !identChar cs[k+6]!) then
        let body ← ppLex (String.ofList (cs.extract (k + 6) e).toList) (lineStart₀ := false)
        out := out.push (.pragma (body.filterMap fun | .tok t => some t | .pragma _ => none))
        i := e; continue
    lineStart := false
    let start := i
    if c == '\\' && (cs[i+1]? == some 'u' || cs[i+1]? == some 'U') then
      let len := if cs[i+1]? == some 'u' then 6 else 10
      throw s!"the universal character name `{String.ofList (cs.extract i (min n (i + len))).toList}`, \
        outside a literal (a unit's identifiers must be ASCII)"
    if c.toNat ≥ 0x80 then
      throw s!"the character U+{String.ofList (Nat.toDigits 16 c.toNat)} outside a literal (a \
        unit's identifiers must be ASCII)"
    if identStart c then
      while i < n && identChar cs[i]! do i := i + 1
      let id := String.ofList (cs.extract start i).toList
      -- An encoding prefix and the literal it starts are one token.
      if ["L", "u", "U", "u8"].contains id && i < n && (cs[i]! == '"' || cs[i]! == '\'') then
        i := literalEnd i
      out := out.push (.tok (String.ofList (cs.extract start i).toList))
    else if c.isDigit || (c == '.' && i + 1 < n && cs[i+1]!.isDigit) then
      i := i + 1
      while i < n && (identChar cs[i]! || cs[i]! == '.' ||
          ((cs[i]! == '+' || cs[i]! == '-') && "eEpP".contains cs[i-1]!)) do
        i := i + 1
      out := out.push (.tok (String.ofList (cs.extract start i).toList))
    else if c == '"' || c == '\'' then
      i := literalEnd i
      out := out.push (.tok (String.ofList (cs.extract start i).toList))
    else
      let rest := String.ofList (cs.extract i (min n (i + 4))).toList
      match punctuators.find? (fun (p : String) => rest.startsWith p) with
      | some p => i := i + p.length; out := out.push (.tok p)
      | none => i := i + 1; out := out.push (.tok c.toString)
  return out

/-- The pragmas that change nothing either compiler does with the program, and which the
toolchain's and the frontend's headers have (`lean.h`, `<stdatomic.h>`): `once`, `GCC` and `clang`
`diagnostic push`, `pop` and `ignored "-W…"` (which change diagnostics only), and `clang
deprecated(<macro>)` (a warning when the macro is used). Clang does not write `once` or `clang
deprecated` in its output, and lean-c-frontend does; so these are dropped from both texts before
they are compared. Every other pragma is refused (`pragmaProblem?`): `STDC FENV_ACCESS`,
`STDC FP_CONTRACT`, `STDC CX_LIMITED_RANGE`, `pack`, `GCC optimize` and the rest change what the
program means or how it is compiled, to one compiler and not necessarily to the other. (A unit and
its own headers may have no pragma at all, not even these: `lexProblem?` in the facet. On the
snapshot lines of a system header these are the only directives admitted, by the facet's
`sourceProblem?`, whose `inertPragma` is this definition, word for word: scripts/c-backend.sh
checks that they agree.) -/
def inertPragma (ts : Array String) : Bool :=
  match ts.toList with
  | ["once"] => true
  | [c, "diagnostic", "push"] | [c, "diagnostic", "pop"] => c == "GCC" || c == "clang"
  | [c, "diagnostic", "ignored", opt] =>
    (c == "GCC" || c == "clang") && opt.length ≥ 4 && opt.startsWith "\"-W" &&
      opt.endsWith "\"" &&
      ((opt.toList.drop 1).dropLast).all fun ch => ch.isAlphanum || ch == '-' || ch == '='
  | ["clang", "deprecated", "(", m, ")"] => m.all fun ch => ch.isAlphanum || ch == '_'
  | _ => false

/-- The builtins' name spaces: an identifier with one of these prefixes, in clang's preprocessed
unit, is one of clang's builtins (or a name a unit may not take), and must be one of the
builtins both compilers are known to evaluate alike (`--builtins`, `clangBuiltins` in the facet). -/
def builtinPrefixes : List String :=
  ["__builtin", "__atomic_", "__c11_atomic_", "__sync_", "__scoped_atomic_", "__opencl_atomic_",
    "__hip_atomic_"]

/-- The position of the `)` that closes the `(` at `ts[i]`, with `(`, `[` and `{` balanced, if
there is one. -/
def closing? (ts : Array String) (i : Nat) : Option Nat := Id.run do
  let mut depth := 0
  for h : j in [i:ts.size] do
    let t := ts[j]
    if t == "(" || t == "[" || t == "{" then depth := depth + 1
    else if t == ")" || t == "]" || t == "}" then
      if depth == 0 then return none
      depth := depth - 1
      if depth == 0 then return if t == ")" then some j else none
  return none

/-- Whether `t` is a decimal integer literal (with suffixes). -/
def decimalLiteral (t : String) : Bool :=
  (t.toList.head?.any (·.isDigit)) && t.toList.all (fun c => c.isDigit || "uUlL".toList.contains c)

/-- Why the builtins of the tokens `ts` (clang's preprocessed unit, which has the frontend's
tokens) are not ones clang and lean-c-frontend evaluate alike, if they are not: every identifier
with a builtin prefix (`builtinPrefixes`) must be one of `allowed`; and `__builtin_expect`, whose
second argument the frontend drops while clang evaluates it, must be called in the one shape
`__builtin_expect ( … , <decimal literal> )`, the `(` right after its name and the `)` closing it
(balanced), so that its last argument is that literal. Any other use (`(__builtin_expect)(…)`, a
parenthesized or computed hint) is refused, fail closed. -/
def builtinProblem? (ts : Array String) (allowed : Array String) : Option String := Id.run do
  for h : i in [0:ts.size] do
    let t := ts[i]
    unless builtinPrefixes.any (fun p => t.startsWith p) do continue
    unless allowed.contains t do
      return some s!"the builtin `{t}`, which clang and lean-c-frontend are not known to evaluate \
        alike (a unit may call {", ".intercalate (allowed.toList.map (s!"`{·}`"))} only)"
    if t == "__builtin_expect" then
      let ok := ts[i+1]? == some "(" && match closing? ts (i + 1) with
        | some j => j ≥ i + 5 && ts[j-2]! == "," && decimalLiteral ts[j-1]!
        | none => false
      unless ok do
        return some s!"`__builtin_expect` not called as `__builtin_expect(…, <integer literal>)` \
          (lean-c-frontend drops its second argument, clang evaluates it)"
  return none

/-- Why the frontend's preprocessed text `fe` and clang's `cl` are not one translation unit to
both, if they are not: either has a token `ppLex` refuses, or a pragma that is not inert
(`inertPragma`), or a `_Pragma` or `__pragma` left as a token; their tokens, without the inert
pragmas, differ (where they first differ); or clang's has a builtin outside `builtins`
(`builtinProblem?`). One mechanism for both texts: clang compiles what it preprocessed, and the
frontend froze what it preprocessed. -/
def tokensProblem? (fe cl : String) (builtins : Array String) : Option String := Id.run do
  let side (who text : String) : Except String (Array String) := do
    let ts ← (ppLex text).mapError (s!"{who}'s preprocessing has " ++ ·)
    let mut out := #[]
    for t in ts do
      match t with
      | .pragma p =>
        unless inertPragma p do
          throw s!"{who}'s preprocessing has the pragma `#pragma {" ".intercalate p.toList}`, \
            which may change what the program means to one compiler and not to the other (a unit \
            and its own headers may have no pragma)"
      | .tok s =>
        if s == "_Pragma" || s == "__pragma" then
          throw s!"{who}'s preprocessing has the operator `{s}`"
        out := out.push s
    return out
  let a ← match side "lean-c-frontend" fe with
    | .ok a => pure a
    | .error e => return some e
  let b ← match side "clang" cl with
    | .ok b => pure b
    | .error e => return some e
  for i in [0:max a.size b.size] do
    if a[i]? != b[i]? then
      let ctx (t : Array String) := " ".intercalate (t.extract (i - min i 8) (i + 4)).toList
      return some s!"clang's preprocessing of the unit is not lean-c-frontend's: at token {i}, lean-c-frontend has \
        `{(a[i]?).getD "<end>"}` and clang `{(b[i]?).getD "<end>"}` (lean-c-frontend: … {ctx a} …; \
        clang: … {ctx b} …)"
  return builtinProblem? b builtins

/-- A `#define` line with no white space in its parameter list, if it has one: lean-c-frontend
writes `#define ADD(x, y) …` and clang's `-dM` `#define ADD(x,y) …`, one definition (C17
6.10.3p2 compares the parameters' spellings, not the white space between them). The replacement
list is left as it is. -/
def normalizeParams (l : String) : String := Id.run do
  let pre := "#define "
  let rest := (l.drop pre.length).toString
  let name := (rest.takeWhile fun c => c != ' ' && c != '(').toString
  let after := (rest.drop name.length).toString
  unless after.startsWith "(" do return l
  let some close := after.toList.idxOf? ')' | return l
  let params := String.ofList ((after.toList.take (close + 1)).filter (· != ' '))
  return pre ++ name ++ params ++ String.ofList (after.toList.drop (close + 1))

/-- The `#define` lines of `text` (a predefined-macro set, `clang -dM` output or a header), each
without trailing spaces (clang writes `#define X ` for an empty `X`) and with its parameter list
normalized (`normalizeParams`). -/
def defineLines (text : String) : Array String :=
  ((text.splitOn "\n").filter (·.startsWith "#define ")).toArray.map
    fun l => normalizeParams (l.dropEndWhile (· == ' ')).toString

/-- The names of the `#undef` lines of `text` (the predefined-macro set's: the standard macros it
lacks and the manifest's `-U` names). -/
def undefNames (text : String) : Array String :=
  ((text.splitOn "\n").filter (·.startsWith "#undef ")).toArray.map
    fun l => ((l.drop "#undef ".length).trimAscii).toString

/-- The name a `#define` line defines: what follows `#define ` up to a `(`, a space or the end. -/
def definedName (l : String) : String :=
  ((l.drop "#define ".length).takeWhile fun c => c != ' ' && c != '(').toString

/-- The macros clang predefines and its `-dM` does not list: `__FLT_EVAL_METHOD__`, a builtin
macro whose value follows `#pragma clang fp eval_method` (docs/INTERFACE.md upstream, *The
predefined macros*). The facet expands each, as `( NAME )`, one per line, with the unit's flags
(`clang -E -P`), and the checker compares the expansion with the set's definition. Kept equal to
`unlistedMacros` in `c/lakefile.lean`, which the checker's arguments name. -/
def unlistedMacros : Array String := #["__FLT_EVAL_METHOD__"]

/-- Why clang's predefined macros are not lean-c-frontend's set for the manifest, `set`
(`Pinned.Manifest.predefines`, lean-c-frontend#279, whose digest the record keeps), if they are
not. `cl` is `clang -dM -E` on an empty unit, with exactly the flags the facet preprocesses the unit
with, and `probe` that clang's expansion of `( NAME )` for each of `unlisted`, one per line
(`clang -E -P`), for the macros `-dM` does not list. Clang's flags `-include` the frontend's
features header (`Headers.features`), which defines `__has_builtin`, `__has_extension`,
`__has_feature`, `__building_module` and the `__lean_cfront_has_*` answers. So:
- no macro clang's `-dM` lists is one the set undefines (its `#undef` lines: the standard macros
  it lacks and the manifest's `-U` names), even one the features header defines;
- every macro clang's `-dM` lists is the set's, with the same `#define` line (the parameters'
  spellings, and the replacement list, spellings and spaces included; `normalizeParams`), or one
  the features header defines, with one of that header's own `#define` lines (and then the set's
  line too, if the set has the name);
- every macro of the set is listed by clang's `-dM`, or is one of `unlisted`, an object-like macro
  whose replacement list is clang's expansion of it;
- each of `unlisted` that the set does not define clang does not expand either.
The dynamic macros and operators (`__FILE__`, `__has_include`, …), which neither lists, are
left to the token comparison (`tokensProblem?`), which stays the end-to-end check. -/
def macrosProblem? (set cl probe : String) (unlisted : Array String)
    (features : String := LeanCFrontend.Headers.features) : Option String := Id.run do
  let setDefs := defineLines set
  let feDefs := defineLines features
  let feNames := feDefs.map definedName
  let clDefs := defineLines cl
  let undefs := undefNames set
  let theirs (n : String) := setDefs.find? (definedName · == n)
  for l in clDefs do
    let n := definedName l
    -- A name the set undefines (a standard macro it lacks, or a `-U` of the manifest) is one
    -- clang may not define, even by the features header.
    if undefs.contains n then
      return some s!"clang predefines `{l}`, which lean-c-frontend's set undefines (`#undef {n}`)"
    if feNames.contains n then
      unless feDefs.contains l do
        return some s!"clang predefines `{l}`, which is not the definition of `{n}` in \
          lean-c-frontend's features header"
      if let some s := theirs n then
        unless s == l do
          return some s!"clang predefines `{l}` (lean-c-frontend's features header) and \
            lean-c-frontend `{s}`"
    else unless setDefs.contains l do
      match theirs n with
      | some s => return some s!"clang predefines `{l}` and lean-c-frontend `{s}`"
      | none => return some s!"clang predefines `{l}`, which lean-c-frontend does not define"
  let lines := ((probe.splitOn "\n").map (·.trimAscii.toString)).filter (!·.isEmpty) |>.toArray
  unless lines.size == unlisted.size do
    return some s!"clang's expansion of {unlisted.toList} has {lines.size} lines"
  for h : i in [0:unlisted.size] do
    let n := unlisted[i]
    if clDefs.any (definedName · == n) then continue
    let line := lines[i]!
    unless line.startsWith "(" && line.endsWith ")" do
      return some s!"clang's expansion of `( {n} )` is `{line}`"
    let got := ((line.drop 1).dropEnd 1).trimAscii.toString
    match theirs n with
    | some s =>
      unless s == s!"#define {n} {got}" || (got.isEmpty && s == s!"#define {n}") do
        return some s!"clang predefines `{n}` as `{got}` and lean-c-frontend `{s}`"
    | none =>
      unless got == n do
        return some s!"clang predefines `{n}` as `{got}`, which lean-c-frontend does not define"
  for s in setDefs do
    let n := definedName s
    unless clDefs.any (definedName · == n) || unlisted.contains n do
      return some s!"lean-c-frontend predefines `{s}`, which clang does not define"
  return none

/-- The first bit-field of the program `p` whose declared type is wider than `int` (an integer
kind or an enumerated type whose compatible type is) and whose width is narrower than that type,
for the message, if there is one. -/
def wideBitField? (p : LeanCFrontend.Ast.Program) (t : LeanCFrontend.Target) : Option String := Id.run do
  for c in p.composites do
    for mem in c.members do
      let some bf := mem.bitField | continue
      let kind? : Option LeanCFrontend.IntKind := match mem.type.ty with
        | .int k => some k
        | .enum id => (p.enums[id]?).map (·.compatible)
        | _ => none
      let some k := kind? | continue
      let size := (t.intLayout k).size
      if size > 4 && bf.width != 8 * size then
        return some s!"the bit-field `{mem.name.getD "<unnamed>"}` of \
          `{if c.isUnion then "union" else "struct"} {c.tag.getD "<untagged>"}`, of width \
          {bf.width} and a type of {8 * size} bits"
  return none

/-- The checks of the unit `u` of the module whose source is `leanFile`, against lean-c-frontend's
pinned environment, and what the facet compiles (see the module doc). In order: the manifest the
unit's locator names, in the Lake package of `leanFile`, is a file there and not a symbolic link
(`Embed.manifestLocator` gives the locator back); it loads with Lake's toolchain `sysroot` for the
toolchain roots and its local binding for machine roots, has the pinned dialect and target,
rejects `bit-field-type` and is the
manifest the record was made with; the unit's record is the expected record checked in beside it (`expectedRecord`); the replay
of that record against the disk (`LeanCFrontend.Pinned.replay`, every lookup, read and query: what
`lean-cfront-embed check` does) observes it again; the pinned frontend elaborates the unit again
and freezes the constant's value exactly, and no bit-field of the program has a type wider than
`int` and a narrower width (`wideBitField?`); and a primary file's bytes, `Included.source`, are
those of the record's first read. It also writes the manifest's predefined-macro set
(`Pinned.Manifest.predefines`) to `preFile`, after checking that its digest is the record's. -/
def checkUnit (u : UnitRecord) (value : Expr) (leanFile sysroot cc : String)
    (textFile preFile : System.FilePath) : ExceptT String IO Json := do
  let what := s!"the unit `{u.const}`"
  let rootE : Except String String ← (LeanCFrontend.Embed.packageRoot leanFile : IO _)
  let root ← match rootE with
    | .ok r => pure r
    | .error e => throw s!"{what}: {e}"
  let manifest := LeanCFrontend.Pinned.joinDisk root u.manifestPath
  unless ← System.FilePath.pathExists manifest do
    throw s!"the manifest {manifest} of {what} does not exist (its locator is \
      `{u.manifestPath}`); restore it, or rebuild the module"
  let locE : Except String String ← (LeanCFrontend.Embed.manifestLocator leanFile manifest : IO _)
  let loc ← match locE with
    | .ok p => pure p
    | .error e => throw s!"the manifest of {what}: {e}"
  unless loc == u.manifestPath do
    throw s!"the manifest of {what} has the locator `{u.manifestPath}`, but {manifest} has the \
      locator `{loc}`"
  let lE : Except String LeanCFrontend.Pinned.Loaded ←
    (LeanCFrontend.Pinned.load manifest (some sysroot) : IO _)
  let l ← match lE with
    | .ok l => pure l
    | .error e => throw s!"the manifest of {what}: {e}"
  let m := l.manifest
  unless m.dialect.name == pinnedDialect do
    throw s!"the manifest {manifest} of {what} gives the dialect `{m.dialect.name}`; the C \
      backend compiles `{pinnedDialect}` only (`-std={pinnedDialect}`), so the manifest must give \
      it"
  -- `NDEBUG` is required for C externs (PLAN.md, *The supported configuration*): the last of the
  -- manifest's macros that names it must define it.
  let ndebug := m.macros.toList.reverse.find? fun
    | .define a => (a.splitOn "=").head! == "NDEBUG"
    | .undef n => n == "NDEBUG"
  unless ndebug matches some (.define _) do
    throw s!"the manifest {manifest} of {what} does not define `NDEBUG`; the C backend requires \
      it for C externs, so the manifest's macros must end with `\{\"define\": \"NDEBUG\"}`"
  unless m.target.name == pinnedTarget do
    throw s!"the manifest {manifest} of {what} gives the target `{m.target.name}`; the C backend \
      compiles for `{pinnedTarget}` only"
  -- A machine root (`usr`, the host's C library headers, bound by `M.local.json` or a roots file)
  -- is a root like any other: every file read through it is pinned by SHA-256 in the record and
  -- checked against clang's dependency list (`reads`, below), and clang searches it in the
  -- manifest's order (`-isystem` for a system root). The record then pins this host's headers, so a
  -- checkout on a machine whose headers differ fails the record check.
  -- GCC's types of bit-fields, which lean-c-frontend gives them and clang does not (an `unsigned
  -- int x : 8` is an `unsigned char` to `_Generic`, `typeof` and `sizeof`): the frontend must
  -- reject their uses (`ProfileFeature.bitFieldType`).
  unless m.profile.rejects .bitFieldType do
    throw s!"the manifest {manifest} of {what} does not reject `bit-field-type`: lean-c-frontend \
      gives bit-fields GCC's types of their widths and clang does not, so the manifest must give \
      `\"reject\": [\"bit-field-type\"]`"
  unless m.digest == u.manifestDigest do
    throw s!"the manifest {manifest} of {what} is not the one its record was made with (SHA-256 \
      {m.digest}, but the record has {u.manifestDigest}); rebuild the module"
  let (r, file, recPath) ← expectedRecord l manifest u
  if let some why ← LeanCFrontend.Pinned.replay l r then
    throw s!"the record {recPath} of {what} does not hold on the disk any more: {why}; rebuild the \
      module (with the library's `cRecords` target in its `extraDepTargets`, see the consumer \
      setup in verified_extern's `c/lakefile.lean`), after `lake exe lean-cfront-embed update` if \
      the change is meant"
  -- The whole frozen value is the frontend's: the pinned frontend elaborates the unit again, from
  -- the disk (a primary file) or from the frozen bytes (an inline unit, at its logical name),
  -- against the expected record, and `include_c`'s own freeze of that result (`freezeLit`) must be
  -- the constant's value exactly. So the program the proofs are about (`Included.elaborated`) is
  -- the one these bytes, this record and this manifest give, not merely a value beside them.
  let src := l.manifest.source ++ "/"
  let runE : Except String LeanCFrontend.Pinned.Run ← (if file then
      LeanCFrontend.Pinned.run l (u.main.drop src.length).toString
    else LeanCFrontend.Pinned.runInline l u.main u.source : IO _)
  let run ← match runE with
    | .ok r => pure r
    | .error e => throw s!"the pinned frontend does not elaborate {what} again: {e}"
  let checkedE ← (LeanCFrontend.Pinned.checkRun run recPath
    "`lake exe lean-cfront-embed update` (or `update-inline`)" (some r) : IO _)
  let (e, run) ← match checkedE with
    | .ok x => pure x
    | .error ds => throw s!"the pinned frontend does not elaborate {what} again: \
        {"; ".intercalate (ds.toList.map (·.render))}"
  -- A bit-field of a type wider than `int` and of a narrower width has GCC's type of its width in
  -- the frontend, whose arithmetic is done at that width (`IntKind.bits`: `x + 1` of an `unsigned
  -- long x : 40` that holds 2^40 - 1 is 0), and its declared type for clang (2^40): refused, in
  -- every structure and union of the program.
  if let some why := wideBitField? e.program m.target then
    throw s!"{what} has {why}: lean-c-frontend computes with it at its width (GCC's type) and clang \
      at its declared type's, so a bit-field of a type wider than `int` must have the type's width"
  -- The frontend's preprocessed text of the unit, the text it elaborated (`elaborateBytes` on the
  -- run's environment reproduces the run, `checkRun`): the facet requires clang's to have the same
  -- tokens (`--same-tokens`).
  let pp := LeanCFrontend.InternalCpp.runPure run.env run.file run.source (track := true)
  unless pp.ok do
    throw s!"the pinned frontend does not preprocess {what} again"
  -- A warning of the frontend's, in its preprocessing or its elaboration, is refused, as clang's
  -- are (`-Werror`): clang says nothing about a system header, and the frontend (which also keeps
  -- quiet there, but for `#warning`, which it reports anyway) may warn where clang does not, for
  -- example in a branch only its own answer to a query takes. The record is written for a run
  -- that warns, so the warning is looked for here.
  if let some d := (pp.diagnostics ++ e.diagnostics).find? (·.severity != .note) then
    throw s!"lean-c-frontend warns about {what}: {d.render}; a unit must preprocess and elaborate \
      without a warning, on either side"
  IO.FS.writeFile textFile pp.text
  let again : LeanCFrontend.Embed.Included :=
    { elaborated := e, record := run.record, manifestPath := u.manifestPath, source := run.source }
  let want := LeanCFrontend.Embed.freezeLit again
  let value := dependentLets value
  unless want == value do
    throw s!"the value of {what} is not the one `include_c` or `inline_c` gives: the pinned frontend, \
      elaborating its source again against its record, freezes another value (another elaborated \
      program, record, manifest locator or source); define it by `include_c` or `inline_c` itself \
      ({firstDifference want value})"
  let sha := LeanCFrontend.Sha256.hexDigest u.source
  if file then
    unless r.events[0]? == some (.read u.main (some sha)) do
      throw s!"the source of {what} (SHA-256 {sha}) is not the primary file its record reads first"
  let some text := String.fromUTF8? u.source
    | throw s!"the source of {what} is not UTF-8"
  -- The directory a quoted include of the unit searches first: that of its logical name.
  let dir := match u.main.revFind? (· == '/') with
    | some p => u.main.extract u.main.startPos p
    | none => u.main
  let lookup ← match LeanCFrontend.Pinned.resolve m l.dirs dir with
    | .ok (.disk d) => pure (← IO.FS.realPath d).toString
    | _ => throw s!"the directory `{dir}` of {what} is not a directory of the disk"
  -- No two roots are one directory: clang names a file by the first prefix map of its real path
  -- (`-fmacro-prefix-map`), so two roots of one directory would give a header found through the
  -- second the first's name in `__FILE__`.
  let disk := l.realDirs.filterMap fun (r, d) => d.map (r.name, ·)
  for h : i in [0:disk.size] do
    for j in [0:i] do
      if disk[i].2 == disk[j]!.2 then
        throw s!"the manifest {manifest} of {what} has the roots `{disk[j]!.1}` and \
          `{disk[i].1}` at one directory ({disk[i].2}); clang could not tell which names a file"
  -- The name of a file in clang's view: the root whose real directory is the longest prefix of its
  -- real path (as clang picks among the prefix maps), then its path there.
  let clangName (real : String) : Option String := Id.run do
    let mut best : Option (String × String) := none
    for (n, d) in disk do
      let pre := if d.endsWith "/" then d else d ++ "/"
      if real.startsWith pre && (best.all fun (_, b) => b.length < d.length) then
        best := some (n, d)
    return best.map fun (n, d) =>
      n ++ "/" ++ (real.drop ((if d.endsWith "/" then d else d ++ "/").length)).toString
  let (macroArgs, hostOnly) ← frontendMacroArgs m cc
  -- The predefined-macro set every unit of the manifest elaborates under (lean-c-frontend#279,
  -- `Pinned.Manifest.predefines`), whose digest the record keeps (`Record.predefines`, which
  -- `checkRun` compared with the run's): the facet requires clang's own, under its flags, to be
  -- this set (`--same-macros`, `macrosProblem?`).
  let set ← match m.predefines with
    | .ok t => pure t
    | .error e => throw s!"the predefined macros of the manifest {manifest} of {what} cannot be \
        written: {e}"
  let setSha := LeanCFrontend.Sha256.hexDigest set.toUTF8
  unless r.predefines == some setSha do
    throw s!"the record {recPath} of {what} does not have the digest of the manifest's predefined \
      macros ({setSha}, `lean-cfront-embed predefines`), but \
      {(r.predefines.map (s!"`{·}`")).getD "none"}; write it again with `lake exe lean-cfront-embed \
      update` (or `update-inline`)"
  IO.FS.writeFile preFile set
  let mut reads := #[]
  for h : k in [0:r.events.size] do
    match r.events[k] with
    | .read p (some h) =>
      -- A primary file's first read is its source (checked above), which clang reads from its
      -- standard input; any other read (an inline unit's file at its own logical name, too) is a
      -- file clang reads.
      if file && k == 0 then continue
      let at_ ← place l p
      if let .ok real := at_.getObjValAs? String "disk" then
        unless clangName real == some p do
          throw s!"the record of {what} reads `{p}` ({real}), which clang names \
            `{(clangName real).getD real}` (the root whose directory is the longest prefix of its \
            path): a file must be read through the innermost root that holds it"
        -- The raw-text scan of clang-only queries applies to the unit's own files: those of user
        -- roots. A header of a system root (the toolchain's, the frontend's, or a machine root's
        -- such as the C library's `usr`, whose `sys/cdefs.h` tests `__has_attribute`) is left to
        -- the checks that see what such a query does, after expansion (`systemRoot`'s argument).
        if !systemRoot m p then
          let bytes ← IO.FS.readBinFile real
          if let some id := (String.fromUTF8? bytes).bind (queryProblem? · hostOnly) then
            throw s!"{what} reads `{p}`, which names `{id}`: clang evaluates it itself, and its \
              answer may differ from lean-c-frontend's"
      reads := reads.push (Json.mkObj [("path", p), ("sha256", h), ("at", at_),
        ("system", systemRoot m p)])
    | .read p none => throw s!"the record of {what} reads `{p}`, which could not be read"
    | .query (.embed ..) => throw s!"{what} uses `#embed` or `__has_embed`, which the C backend \
        does not compile"
    | .query (.find op n ..) =>
      unless plainName n do
        throw s!"{what} looks for `{n}` (`{repr op}`), which is not a plain relative path: \
          lean-c-frontend and clang may resolve it differently"
    | _ => pure ()
  if let some id := (String.fromUTF8? u.source).bind (queryProblem? · hostOnly) then
    throw s!"{what} names `{id}`: clang evaluates it itself, and its answer may differ from \
      lean-c-frontend's"

  let roots := l.realDirs.map fun (r, d) => Json.mkObj [("name", r.name), ("system", r.system),
    ("search", r.search), ("frontend", r.kind == .frontend), ("dir", (d.map Json.str).getD .null)]
  let macros := m.macros.map fun
    | .define a => Json.arr #["define", a]
    | .undef n => Json.arr #["undef", n]
  return Json.mkObj [("kind", if file then "file" else "inline"), ("source", text),
    ("manifestFile", manifest), ("record", recPath), ("lookupDir", lookup),
    ("dialect", m.dialect.name), ("roots", Json.arr roots), ("macros", Json.arr macros),
    ("macroArgs", Json.arr (macroArgs.map Json.str)), ("minimalMath", m.minimalMath),
    ("frontendText", textFile.toString),
    ("predefinesFile", preFile.toString),
    ("reads", Json.arr reads)]

end VerifiedExternC.Units

open VerifiedExternC.Units in
def main (args : List String) : IO UInt32 := do
  if let ["--same-macros", set, cl, "--unlisted", ns, probe] := args then
    let names := ((ns.splitOn ",").filter (!·.isEmpty)).toArray
    unless names == unlistedMacros do
      IO.eprintln s!"verified_extern_c_units: the facet probes the macros {names.toList}, not \
        {unlistedMacros.toList}"
      return 1
    match macrosProblem? (← IO.FS.readFile set) (← IO.FS.readFile cl) (← IO.FS.readFile probe)
        names with
    | none => return 0
    | some why =>
      IO.eprintln s!"verified_extern_c_units: clang's predefined macros are not lean-c-frontend's \
        for the unit's manifest: {why}"
      return 1
  if let ["--same-tokens", fe, cl, "--builtins", bs] := args then
    let builtins := ((bs.splitOn ",").filter (!·.isEmpty)).toArray
    match tokensProblem? (← IO.FS.readFile fe) (← IO.FS.readFile cl) builtins with
    | none => return 0
    | some why =>
      IO.eprintln s!"verified_extern_c_units: {why}"
      return 1
  let (mode, args) := match args with
    | "--setup" :: setup :: "--all" :: rest => (some none, "--setup" :: setup :: rest)
    | "--setup" :: setup :: "--lean-file" :: f :: "--cc" :: cc :: rest =>
      (some (some (f, cc)), "--setup" :: setup :: rest)
    | _ => (none, args)
  let usage := "usage: verified_extern_c_units --setup <setup.json> [--all | --lean-file <F> \
    --cc <clang>] <module> <out.json>"
  let some leanFile? := mode | IO.eprintln usage; return 2
  let all := leanFile?.isNone
  let ["--setup", setup, modS, out] := args | IO.eprintln usage; return 2
  let mod := modS.toName
  let sysroot ← findSysroot
  initSearchPath sysroot
  let arts ← loadSetupArts setup
  let env ← match ← (importExact #[mod] (some arts) (sysroot / "lib" / "lean")).run with
    | .ok env => pure env
    | .error e => IO.eprintln s!"verified_extern_c_units: {e}"; return 1
  let some idx := env.getModuleIdx? mod
    | IO.eprintln s!"verified_extern_c_units: `{mod}` is not loaded"; return 1
  let csimp := csimpEntries env
  let mut recs := #[]
  let idxs := if all then (List.range env.header.moduleNames.size).toArray else #[idx.toNat]
  for i in idxs do
    let owner := env.header.moduleNames[i]!
    for n in env.header.moduleData[i]!.constNames do
      unless (match n with | .str _ s => s == manifestSuffix | _ => false) do continue
      if let .error e ← (checkOne env csimp [cValidator] owner n).run then
        IO.eprintln s!"verified_extern_c_units: {owner}: {e}"; return 1
      let some (.defnInfo { value := .lit (.strVal text), .. }) := env.find? n
        | IO.eprintln s!"verified_extern_c_units: `{n}` is not a string literal"; return 1
      let m ← match Manifest.parse text with
        | .ok m => pure m
        | .error e => IO.eprintln s!"verified_extern_c_units: `{n}`: {e}"; return 1
      let units ← match manifestUnits m with
        | .ok us => pure us
        | .error e => IO.eprintln s!"verified_extern_c_units: {e}"; return 1
      let some spec := env.find? m.spec
        | IO.eprintln s!"verified_extern_c_units: the spec `{m.spec}` is missing"; return 1
      let mut us := #[]
      for u in units do
        let c ← match ← (runMeta env (unitRecord u) |>.toBaseIO) with
          | .ok c => pure c
          | .error e => IO.eprintln s!"verified_extern_c_units: `{m.decl}`: {e}"; return 1
        let base := [("const", (nameToJson u).compress), ("name", u.toString), ("main", c.main),
          ("manifestPath", c.manifestPath), ("sourceHash", c.hash)]
        let extra ← match leanFile? with
          | none => pure []
          | some (f, cc) =>
            let some (.defnInfo { value, .. }) := env.find? u
              | IO.eprintln s!"verified_extern_c_units: the unit `{u}` is not a definition"; return 1
            match ← (checkUnit c value f sysroot.toString cc
                (System.FilePath.mk (out ++ ".frontend.i"))
                (System.FilePath.mk (out ++ ".predefines.h"))).run with
            | .ok (.obj kvs) => pure (kvs.toList.map fun (k, v) => (k, v))
            | .ok _ => pure []
            | .error e => IO.eprintln s!"verified_extern_c_units: {e}"; return 1
        us := us.push (Json.mkObj (base.map (fun (k, v) => (k, Json.str v)) ++ extra))
      recs := recs.push <| Json.mkObj [("module", owner.toString), ("decl", m.decl.toString),
        ("symbol", m.symbol), ("cPrototype", m.cPrototype), ("spec", m.spec.toString),
        ("specTypeHash", toString spec.type.hash),
        ("compiler", (m.compiler.map (·.toString)).getD ""), ("units", Json.arr us)]
  IO.FS.writeFile out ((Json.arr recs).compress ++ "\n")
  return 0
