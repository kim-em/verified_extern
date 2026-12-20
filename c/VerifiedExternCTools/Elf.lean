/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/

/-!
# ELF64 and `ar` archives, read from the bytes themselves

For the image check (`verified_extern_c_imagecheck`): the symbol tables of relocatable objects,
archive members, shared objects and linked executables, x86-64 little-endian ELF64 only. No text
tool sits between the bytes and the check: every offset is bounds-checked, and names are the exact
bytes of their string table. (The `verified_extern.o` facet has its own reader of relocatable
objects, in `c/lakefile.lean`, since a lakefile cannot import a package's modules.)
-/

namespace VerifiedExternC.Elf

/-- One symbol. -/
structure Sym where
  name : String
  bind : Nat
  type : Nat
  shndx : Nat
  value : Nat
  deriving Inhabited

/-- One section header. -/
structure Sec where
  name : String
  type : Nat
  flags : Nat
  deriving Inhabited

/-- What the image check reads of an ELF file: its type (`ET_REL` 1, `ET_EXEC` 2, `ET_DYN` 3), its
sections, and the symbols of its `.symtab` (`SHT_SYMTAB`) and `.dynsym` (`SHT_DYNSYM`) tables. -/
structure File where
  etype : Nat
  secs : Array Sec
  syms : Array Sym
  dynsyms : Array Sym

/-- Little-endian unsigned integer of `n` bytes at `off`. -/
def le (b : ByteArray) (off n : Nat) : Except String Nat := do
  unless off + n ≤ b.size do throw s!"a read past the end (offset {off})"
  let mut acc := 0
  for i in [0:n] do
    acc := acc + (b.get! (off + i)).toNat <<< (8 * i)
  return acc

/-- The NUL-terminated UTF-8 string at `off` of the string table `[start, start + size)`. -/
def cstr (b : ByteArray) (start size off : Nat) : Except String String := do
  unless off < size && start + size ≤ b.size do throw "a name outside its string table"
  let mut i := start + off
  while i < start + size && b.get! i != 0 do i := i + 1
  unless i < start + size do throw "an unterminated name"
  match String.fromUTF8? (b.extract (start + off) i) with
  | some s => return s
  | none => throw "a name that is not UTF-8"

def bindName : Nat → String
  | 0 => "LOCAL" | 1 => "GLOBAL" | 2 => "WEAK" | 10 => "GNU_UNIQUE" | n => s!"binding {n}"

def typeName : Nat → String
  | 0 => "NOTYPE" | 1 => "OBJECT" | 2 => "FUNC" | 3 => "SECTION" | 4 => "FILE"
  | 5 => "COMMON" | 6 => "TLS" | 10 => "IFUNC" | n => s!"type {n}"

/-- Whether `b` starts with the ELF magic. -/
def isElf (b : ByteArray) : Bool :=
  b.size ≥ 4 && b.get! 0 == 0x7f && b.get! 1 == 0x45 && b.get! 2 == 0x4c && b.get! 3 == 0x46

/-- Read an x86-64 little-endian ELF64 file. -/
def read (b : ByteArray) : Except String File := do
  unless b.size ≥ 64 && isElf b do throw "no ELF header"
  unless (← le b 4 1) == 2 && (← le b 5 1) == 1 do throw "not little-endian ELF64"
  let etype ← le b 16 2
  unless [1, 2, 3].contains etype && (← le b 18 2) == 62 do
    throw "not an x86-64 relocatable object, executable or shared object"
  let shoff ← le b 40 8
  let shentsize ← le b 58 2
  let shnum ← le b 60 2
  let shstrndx ← le b 62 2
  unless shentsize == 64 && shnum > 0 && shstrndx < shnum do throw "unexpected section headers"
  let hdr (i off n : Nat) := le b (shoff + 64 * i + off) n
  let (strOff, strSize) := (← hdr shstrndx 24 8, ← hdr shstrndx 32 8)
  let mut secs := #[]
  for i in [0:shnum] do
    let name ← if i == 0 then pure "" else cstr b strOff strSize (← hdr i 0 4)
    let type ← hdr i 4 4
    let flags ← hdr i 8 8
    secs := secs.push { name, type, flags }
  let table (kind : Nat) : Except String (Array Sym) := do
    let idx := (List.range shnum).filter fun i => secs[i]!.type == kind
    if idx.length > 1 then throw s!"{idx.length} symbol tables of type {kind}"
    let [st] := idx | return #[]
    let (off, size, link, ent) := (← hdr st 24 8, ← hdr st 32 8, ← hdr st 40 4, ← hdr st 56 8)
    unless ent == 24 && size % 24 == 0 && link < shnum && secs[link]!.type == 3 do
      throw "an unexpected symbol table header"
    let (nOff, nSize) := (← hdr link 24 8, ← hdr link 32 8)
    let mut syms := #[]
    for k in [0:size / 24] do
      let e := off + 24 * k
      let nameOff ← le b e 4
      let info ← le b (e + 4) 1
      let name ← if nameOff == 0 then pure "" else cstr b nOff nSize nameOff
      let shndx ← le b (e + 6) 2
      let value ← le b (e + 8) 8
      syms := syms.push { name, bind := info / 16, type := info % 16, shndx, value }
    return syms
  let syms ← table 2
  let dynsyms ← table 11
  return { etype, secs, syms, dynsyms }

/-- The members of a (GNU or BSD-style, not thin) `ar` archive: each regular member's name (from
the long-name table if needed) and bytes. The symbol index (`/`, `/SYM64/`) and the long-name table
(`//`) are not members. -/
def archiveMembers (b : ByteArray) : Except String (Array (String × ByteArray)) := do
  let magic := "!<arch>\n".toUTF8
  unless b.size ≥ 8 && b.extract 0 8 == magic do throw "not an `ar` archive (or a thin one)"
  let mut off := 8
  let mut longNames := ByteArray.empty
  let mut out := #[]
  while off < b.size do
    unless off + 60 ≤ b.size do throw "a truncated member header"
    let field (i n : Nat) : String :=
      ((String.fromUTF8? (b.extract (off + i) (off + i + n))).getD "").trimAsciiEnd.toString
    unless b.get! (off + 58) == 0x60 && b.get! (off + 59) == 0x0a do
      throw s!"a member header without its terminator (offset {off})"
    let name := field 0 16
    let some size := (field 48 10).toNat? | throw s!"a member size that is not a number ({off})"
    let start := off + 60
    unless start + size ≤ b.size do throw "a member past the end of the archive"
    let data := b.extract start (start + size)
    if name == "/" || name == "/SYM64/" then
      pure ()
    else if name == "//" then
      longNames := data
    else
      let real ← if name.startsWith "/" then do
          let some k := (name.drop 1).toString.toNat? | throw s!"the member name `{name}`"
          let mut j := k
          while j < longNames.size && longNames.get! j != 0x0a do j := j + 1
          match String.fromUTF8? (longNames.extract k j) with
          | some s => pure ((s.dropSuffix "/").toString)
          | none => throw "a long member name that is not UTF-8"
        else pure ((name.dropSuffix "/").toString)
      out := out.push (real, data)
    off := start + size + size % 2
  return out

end VerifiedExternC.Elf
