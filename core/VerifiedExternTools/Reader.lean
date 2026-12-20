/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VerifiedExtern.Manifest
import VerifiedExtern.Hygiene
import VerifiedExtern.Premise
import VerifiedExtern.Backend
import Lean.Compiler.IR.CompilerM
import Lean.Compiler.ExternAttr
import Lean.Compiler.ExportAttr
import Lean.Compiler.CSimpAttr
import Lean.Compiler.ImplementedByAttr
import Lean.Compiler.InlineAttrs
import Lean.Util.CollectAxioms
import Lean.Util.Path
import Lean.OriginalConstKind
import Lean.Meta.Basic

/-!
# The reader

```
<reader> [--min-level clang|lvcc] [--setup <setup.json>] <module>...
```

A reader executable is `VerifiedExtern.Reader.main` with the validators of the backends it knows
(`Validator`). Each backend package builds one for its backends; `core`'s own `verified_extern_read`
knows none, and the tests' knows the test backend. It imports the modules (from the search path,
`LEAN_PATH`, or from the exact files a `--setup` file names: `importExact`), at the private level
and without running any of their initializers, and checks every verified extern in the imported
environment, the given modules' imports included, against the final environment, independently of
the attribute (PLAN.md, *IR signatures*, *The reader*). The checks are on the compiled modules, so
they see what was added after the attribute ran, in the same module or a later one:
1. every manifest `X._vx_manifest` is a string literal definition that parses, and records `X`, the
   module that declares it, and a backend whose validator the reader has;
2. `X` is a definition whose value is the manifest's prototype up to eta, not named `…._boxed`,
   with exactly one extern entry, `standard all S`, where `S` is the manifest's symbol and passes
   the hygiene check (with the backend's owned prefix);
3. neither `X` (beyond that entry) nor the prototype has `@[implemented_by]`, `@[export]`, a
   `@[csimp]` lemma or an extern registration, and `X` has no `@[macro_inline]`;
4. the manifest's spec is a theorem whose axioms are the standard three, and the backend's
   validator re-derives the binding from the spec's statement and accepts it against the manifest
   (`Validator.check`);
5. `X`'s final IR signature (`getImpureSignature?`) classifies to the manifest's signature, and
   EmitC's prototype for it is the manifest's;
6. every verified symbol is bound once: no two manifests share one; and in every module outside
   the toolchain (`Init`, `Std`, `Lean`, `Lake`), as `asm_extern`'s reader requires for its
   namespace (PLAN.md, *Verified symbols are reserved*):
   - every `standard` extern name and every export name is a single canonical C identifier, and
     begins with a verified prefix (`Hygiene.verifiedPrefixes`) only if it is a checked verified
     binding (a prefix is matched at the start of the name);
   - no `inline` extern pattern contains a verified prefix anywhere, or the hazardous syntax that
     could name a symbol without spelling it, or a placeholder `#N` out of range or next to an
     identifier character (`inlineHazard?`);
   - no declaration (of any kind) has the type `@X = @g` or `@P = @g` for a verified `X` or its
     prototype `P`, other than `@X = @P` and `@P = @X` (such as the equation lemma `X.eq_1`).
     An `attribute [local csimp]` leaves no entry in the module, but `@[csimp]` accepts only
     declarations of exactly that type, so refusing them refuses the local lemmas too. A local
     `macro_inline` is not possible: Lean's `macro_inline` is global only, and only in the
     declaration's own module, where the reader sees it (3).

The toolchain's modules are recognised by their `.olean`'s place under the sysroot, not by name.
Whether the spec's proof was checked by the kernel is the replay's question, not the reader's: the
reader trusts the `.olean` files it imports.
-/

open Lean Meta

namespace VerifiedExtern.Reader

def standardAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

/-- Run `x` in `env`. -/
def runCore {α} (env : Environment) (x : CoreM α) : IO α := do
  let (a, _) ← x.toIO { fileName := "<verified_extern_read>", fileMap := default } { env }
  return a

/-- Run `x` in `env`. -/
def runMeta {α} (env : Environment) (x : MetaM α) : IO α := runCore env x.run'

/-- A backend's half of the reader: it re-derives the binding from the spec's statement in the
final environment and compares it with the manifest. -/
structure Validator where
  /-- `Backend.id`. -/
  id : Name
  /-- `Backend.symbolPrefix`. -/
  symbolPrefix : String
  /-- `stmt` is the statement of the manifest's spec, already known to be a theorem with the
  standard axioms, without the platform premise (`premised` says whether it was there). -/
  check : Environment → Manifest → (stmt : Expr) → (premised : Bool) → ExceptT String IO Unit

structure Checked where
  decl : Name
  prototype : Name
  symbol : String
  compiler : Option Name

/-- The `@[csimp]` replacements of every imported module, from the modules' stored entries (the
extension's state is not loaded: the reader runs no initializer of the modules it reads). -/
def csimpEntries (env : Environment) : NameMap Name := Id.run do
  let mut m : NameMap Name := {}
  for i in [0:env.header.moduleNames.size] do
    for e in Compiler.CSimp.ext.ext.getModuleEntries env i (level := .private) do
      match e with
      | .global e | .scoped _ e => m := m.insert e.fromDeclName e.thmName
  return m

def checkOne (env : Environment) (csimp : NameMap Name) (validators : List Validator) (mod : Name)
    (mname : Name) : ExceptT String IO Checked := do
  let x := mname.getPrefix
  let text ← match env.find? mname with
    | some (.defnInfo { type := .const ``String [], value := .lit (.strVal t), levelParams := [], .. }) =>
      pure t
    | _ => throw s!"`{mname}` is not a string literal definition"
  let m ← match Manifest.parse text with
    | .ok m => pure m
    | .error e => throw s!"the manifest of `{x}` cannot be read: {e}"
  unless m.decl == x do throw s!"`{mname}` records the declaration `{m.decl}`"
  unless m.module == mod do
    throw s!"the manifest of `{x}` records the module `{m.module}`, but it is in `{mod}`"
  let some v := validators.find? (·.id == m.backend)
    | throw s!"the manifest of `{x}` records the backend `{m.backend}`, which this reader does not \
        know (it knows {validators.map (·.id)})"
  -- 2. The declaration.
  let some (.defnInfo d) := env.find? x | throw s!"`{x}` is not a definition"
  unless (match d.value.eta with | .const p _ => p == m.prototype | _ => false) do
    throw s!"`{x}` is not defined as its recorded prototype `{m.prototype}`"
  if x matches .str _ "_boxed" then throw s!"`{x}` is named like a boxed variant"
  if let some why := Hygiene.symbolProblem? m.symbol v.symbolPrefix then
    throw s!"the symbol `{m.symbol}` of `{x}` is not allowed: {why}"
  match getExternAttrData? env x with
  | some { entries := [.standard `all s] } =>
    unless s == m.symbol do
      throw s!"`{x}` is registered as the extern `{s}`, but its manifest records `{m.symbol}`"
  | _ => throw s!"`{x}` must have exactly one extern entry, `standard all {m.symbol}`"
  -- 3. Overrides.
  for n in [x, m.prototype] do
    if let some q := Compiler.getImplementedBy? env n then
      throw s!"`{n}` has `@[implemented_by {q}]`"
    if let some t := csimp.find? n then
      throw s!"`{n}` is replaced by the `@[csimp]` lemma `{t}`"
    if let some e := getExportNameFor? env n then
      throw s!"`{n}` has `@[export {e}]`"
  if isExtern env m.prototype then
    throw s!"the prototype `{m.prototype}` of `{x}` is an extern"
  if Compiler.hasMacroInlineAttribute env x then
    throw s!"`{x}` has `@[macro_inline]`"
  -- 4. The spec.
  let some s := env.find? m.spec | throw s!"the spec `{m.spec}` of `{x}` is not in the environment"
  -- A theorem imported from a `module` can appear as an axiom; its original kind is recorded.
  unless s matches .thmInfo _ || getOriginalConstKind? env m.spec matches some .thm do
    throw s!"the spec `{m.spec}` of `{x}` is not a theorem"
  let axioms : Array Name ← (runCore env (collectAxioms m.spec) : IO _)
  let bad := axioms.filter (!standardAxioms.contains ·)
  unless bad.isEmpty do throw s!"the spec `{m.spec}` of `{x}` depends on {bad.toList}"
  -- The platform premise, stripped as the attribute strips it.
  let (premised, stmt) ← (runMeta env (stripPlatformPremise s.type) : IO _)
  if premised then
    if let some why := platformPremiseProblem? m.signature.hasUSize then
      throw s!"the spec `{m.spec}` of `{x}` is stated under `System.Platform.numBits = 64`, but {why}"
  v.check env m stmt premised
  let head := stmt.getAppFn.constName
  unless (List.range env.header.moduleNames.size).any (fun i =>
      (backendRegExt.getModuleEntries env i).any fun (id, h, _) => id == m.backend && h == head) do
    throw s!"no imported module records the registration of the backend `{m.backend}` for \
      `{head}`, the head of the statement of `{m.spec}`"
  -- 5. The final IR signature.
  let some fs ← (runCore env (Compiler.LCNF.getImpureSignature? x) : IO _)
    | throw s!"`{x}` has no IR signature (it was not compiled)"
  let sig ← match Sig.ofImpure fs with
    | .ok s => pure s
    | .error e => throw s!"`{x}` has an unsupported final IR signature: {e}"
  unless sig == m.signature do
    throw s!"the final IR signature of `{x}` is `{sig.text}`, but its manifest records \
      `{m.signature.text}`"
  unless sig.cPrototype m.symbol == m.cPrototype do
    throw s!"the manifest of `{x}` records the C prototype `{m.cPrototype}`, but EmitC declares \
      `{sig.cPrototype m.symbol}`"
  return { decl := x, prototype := m.prototype, symbol := m.symbol, compiler := m.compiler }

/-- Substrings that an `inline` extern pattern outside the toolchain may not contain, as in
`asm_extern`'s reader: preprocessor tokens and digraphs, line continuations, string and character
literals (which can paste a name in pieces), statements and blocks, and declarations of aliases. -/
def inlineForbidden : Array (String × String) :=
  #[("%:", "`%:`"), ("??=", "`??=`"), ("\\", "a backslash"), ("\n", "a newline"),
    ("\r", "a carriage return"), ("_Pragma", "`_Pragma`"), ("__pragma", "`__pragma`"),
    ("asm", "`asm`"), ("{", "`{`"), ("}", "`}`"), (";", "`;`"), ("\"", "a string literal"),
    ("'", "a character literal"), ("__attribute__", "`__attribute__`"),
    ("__declspec", "`__declspec`"), ("__extension__", "`__extension__`"),
    ("typeof", "`typeof`")]

/-- Why the inline pattern `p`, of an extern with `arity` arguments, is not allowed, if it is not:
a `#` that is not an argument placeholder `#N` with `1 ≤ N ≤ arity` (Lean's expansion substitutes
nothing for an out-of-range placeholder, `expandExternPatternAux`), a placeholder next to an
identifier character (which would paste the argument into a name), a forbidden substring, or
unbalanced parentheses. -/
def inlineHazard? (p : String) (arity : Nat) : Option String := Id.run do
  let cs := p.toList.toArray
  let isIdent (c : Char) := c.isAlphanum || c == '_' || c == '$'
  let mut i := 0
  while i < cs.size do
    if cs[i]! == '#' then
      let mut j := i + 1
      let mut n := 0
      while j < cs.size && cs[j]!.isDigit do
        n := 10 * n + (cs[j]!.toNat - '0'.toNat); j := j + 1
      if j == i + 1 then return some "`#` other than an argument placeholder `#N`"
      unless 1 ≤ n && n ≤ arity do
        return some s!"the placeholder `#{n}` outside the {arity} arguments"
      if (i > 0 && isIdent cs[i-1]!) || (j < cs.size && isIdent cs[j]!) then
        return some s!"the placeholder `#{n}` next to an identifier character"
      i := j
    else
      i := i + 1
  for (t, shown) in inlineForbidden do
    if (p.splitOn t).length > 1 then return some shown
  let mut depth : Int := 0
  for c in cs do
    if c == '(' then depth := depth + 1
    if c == ')' then
      depth := depth - 1
      if depth < 0 then return some "unbalanced parentheses"
  if depth != 0 then return some "unbalanced parentheses"
  return none

/-- The toolchain's modules, whose extern entries are Lean's own: a module under `Init`, `Std`,
`Lean` or `Lake` whose `.olean` is the toolchain's own (under the sysroot's `lib/lean`), not a
workspace module of the same name found earlier on the search path. -/
def isToolchainModule (libDir : System.FilePath) (m : Name)
    (arts : NameMap ImportArtifacts := {}) : IO Bool := do
  unless [`Init, `Std, `Lean, `Lake].contains m.getRoot do return false
  let olean ← match (arts.find? m).bind (·.olean?) with
    | some f => pure f
    | none => findOLean m
  let olean ← IO.FS.realPath olean
  let libDir ← IO.FS.realPath libDir
  return olean.toString.startsWith (libDir.toString ++ System.FilePath.pathSeparator.toString)

/-- The verified prefix a C identifier begins with, if any. -/
def verifiedPrefixOf? (s : String) : Option String :=
  Hygiene.verifiedPrefixes.find? (s.startsWith ·)

/-- A verified prefix that occurs anywhere in `s` (for inline C text), if any. -/
def containsVerifiedPrefix (s : String) : Option String :=
  Hygiene.verifiedPrefixes.find? fun p => (s.splitOn p).length > 1

/-- The arguments Lean's C emitter passes to an inline pattern of `n`: the parameters of its IR
declaration. -/
def inlineArity? (env : Environment) (n : Name) : Option Nat :=
  (IR.findEnvDecl env n).map (·.params.size)

/-- The guarantee levels in order (PLAN.md, *Compilers and guarantee levels*). -/
def compilerRank? : Name → Option Nat
  | `clang => some 1
  | `lvcc => some 2
  | _ => none

def usage : String :=
  "usage: <reader> [--min-level clang|lvcc] [--setup <setup.json>] <module>..."

/-- Import `mods` at the private level. With `some arts` (from `--setup`, even an empty map), Lean
reads each module that `arts` names from exactly the files given there, not from the search path;
every other module it loads must then be the toolchain's own (`isToolchainModule`). A build tool
such as Lake passes the artifacts it fetched for this build, which, with its artifact cache, may
exist only in the cache, or differ from a stale copy that `LEAN_PATH` would find. -/
def importExact (mods : Array Name) (arts? : Option (NameMap ImportArtifacts))
    (libDir : System.FilePath) : ExceptT String IO Environment := do
  let env ← importModules (mods.map ({ module := · })) {} (arts := arts?.getD {})
  if let some arts := arts? then
    for m in env.header.moduleNames do
      unless arts.contains m || (← isToolchainModule libDir m) do
        throw s!"the module `{m}` was loaded from the search path, not from the artifacts the \
          build passed (--setup)"
  return env

/-- The import artifacts of a module setup file (`lean --setup`'s format, `Lean.ModuleSetup`). -/
def loadSetupArts (file : System.FilePath) : IO (NameMap ImportArtifacts) :=
  return (← ModuleSetup.load file).importArts

/-- The reader, with the given validators. -/
def main (validators : List Validator) (args : List String) : IO UInt32 := do
  -- `--min-level L`: every binding the reader checks must have been built at level `L` or higher
  -- (PLAN.md, *Compilers and guarantee levels*: for example `lvcc` for a release executable).
  let (required?, args) := match args with
    | "--min-level" :: c :: rest => (some c.toName, rest)
    | _ => (none, args)
  if let some r := required? then
    if (compilerRank? r).isNone then IO.eprintln usage; return 2
  -- `--setup F`: import from the artifacts that `F` names (`importExact`).
  let (setup?, args) := match args with
    | "--setup" :: f :: rest => (some f, rest)
    | _ => (none, args)
  if args.isEmpty || args.any (·.startsWith "-") then IO.eprintln usage; return 2
  let mods := args.map String.toName
  let sysroot ← findSysroot
  initSearchPath sysroot
  let libDir := sysroot / "lib" / "lean"
  let arts? ← setup?.mapM loadSetupArts
  let arts := arts?.getD {}
  let env ← match ← (importExact mods.toArray arts? libDir).run with
    | .ok env => pure env
    | .error e => IO.eprintln s!"verified_extern_read: {e}"; return 1
  let csimp := csimpEntries env
  let mut checked : Array Checked := #[]
  -- Every module of the environment: the given ones and everything they import.
  for h : idx in [0:env.header.moduleNames.size] do
    let mod := env.header.moduleNames[idx]
    for n in env.header.moduleData[idx]!.constNames do
      if (match n with | .str _ s => s == manifestSuffix | _ => false) then
        match ← (checkOne env csimp validators mod n).run with
        | .ok c =>
          -- A binding of a backend with no choice of compiler (assembly) has its own guarantee,
          -- and the level does not apply to it.
          if let (some r, some bc) := (required?, c.compiler) then
            unless (compilerRank? bc).getD 0 ≥ (compilerRank? r).getD 0 do
              IO.eprintln s!"verified_extern_read: {mod}: `{c.decl}` was built with \
                the compiler `{bc}`, below \
                the required level `{r}`"
              return 1
          IO.println s!"verified_extern_read: {mod}: {c.decl} as {c.symbol}: ok"
          checked := checked.push c
        | .error e => IO.eprintln s!"verified_extern_read: {mod}: {e}"; return 1
  -- 6. Symbols.
  let mut bound : Std.HashMap String Name := {}
  for c in checked do
    if let some d := bound.get? c.symbol then
      IO.eprintln s!"verified_extern_read: the symbol `{c.symbol}` is bound to both `{d}` and `{c.decl}`"
      return 1
    bound := bound.insert c.symbol c.decl
  let fail (msg : String) : IO UInt32 := do
    IO.eprintln s!"verified_extern_read: {msg}"; return 1
  -- Each verified declaration and its prototype, with the other one of the pair.
  let partner : NameMap Name :=
    checked.foldl (fun s c => (s.insert c.decl c.prototype).insert c.prototype c.decl) {}
  for h : idx in [0:env.header.moduleNames.size] do
    let mod := env.header.moduleNames[idx]
    if ← isToolchainModule libDir mod arts then continue
    for n in env.header.moduleData[idx]!.constNames do
      if let some { entries := es } := getExternAttrData? env n then
        for e in es do
          match e with
          | .standard _ sym =>
            unless Hygiene.isCIdent sym do
              return ← fail s!"{mod}: `{n}` has the extern entry `\"{sym}\"`, which is not a \
                single canonical C identifier"
            if (verifiedPrefixOf? sym).isSome && bound.get? sym != some n then
              return ← fail s!"{mod}: `{n}` has the extern entry `{sym}`, in a verified prefix, \
                but is not a checked verified binding"
          | .inline _ pat =>
            if let some p := containsVerifiedPrefix pat then
              return ← fail s!"{mod}: `{n}` has an inline extern pattern that contains the \
                verified prefix `{p}`"
            let some arity := inlineArity? env n
              | return ← fail s!"{mod}: `{n}` has an inline extern pattern but no IR declaration"
            if let some why := inlineHazard? pat arity then
              return ← fail s!"{mod}: `{n}` has an inline extern pattern with {why}"
          | _ => pure ()
      -- A `@[csimp]` lemma for a verified declaration or its prototype, even one used only as
      -- `attribute [local csimp]`, which leaves no entry: `@[csimp]` accepts only a declaration
      -- whose type is syntactically `@f = @g` (`isConstantReplacement?`, of any kind: a `def`
      -- proof is accepted too), so every such declaration is
      -- refused, except `@X = @P` and `@P = @X` (such as `X`'s equation lemma `X.eq_1`), which
      -- replace one by the other: the prototype is the reference, and `X` is bound to it.
      if let some ci := env.find? n then
        if let some (_, .const f _, .const g _) := ci.type.eq? then
          if (partner.find? f).any (· != g) then
            return ← fail s!"{mod}: `{n}` states `@{f} = @{g}` for the verified declaration or \
              prototype `{f}`, so it could be a `@[csimp]` lemma for it"
      if let some ex := getExportNameFor? env n then
        unless (match ex with | .str .anonymous s => Hygiene.isCIdent s | _ => false) do
          return ← fail s!"{mod}: `{n}` has the export name `{ex}`, which is not a single canonical \
            C identifier"
        if let some p := verifiedPrefixOf? ex.toString then
          return ← fail s!"{mod}: `{n}` is exported as `{ex}`, in the verified prefix `{p}`"
  IO.println s!"verified_extern_read: {checked.size} externs checked"
  return 0

end VerifiedExtern.Reader
