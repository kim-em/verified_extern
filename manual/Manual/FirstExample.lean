/-
Copyright (c) 2026 Lean FRO, LLC.
Released under the Apache License 2.0; see LICENSE and NOTICE.
-/
import VersoManual
import VerifiedExternC
import Manual.FileListing

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open Manual.FileListing

-- The spec's statement is wider than Verso's default of 60 columns.
set_option verso.code.warnLineLength 100

#doc (Manual) "A first example" =>
%%%
tag := "first-example"
file := "first-example"
%%%

The smallest example is a function that doubles a {name}`UInt64`, with its C written inline.
It is one of the C backend's examples, built and difftested with the backend:

```leanFile "c/examples/Examples/Double.lean" (name := "Double.lean")
/-! Doubling a word, in C written inline (`inline_c`), bound to its Lean definition. The unit's
quoted include, `double.h`, resolves relative to this module's directory.

STAND-IN proof: `LeanCImplements` states nothing yet (decision 9 a). -/

namespace Examples.Double

def double.prototype (x : UInt64) : UInt64 := x + x

def unit : CFrontend.FrozenUnit := inline_c r#"
#include <stdint.h>
#include "double.h"

uint64_t vx_double(uint64_t x) { return VX_DOUBLE(x); }
"#

theorem double.spec : LeanFFI.LeanCImplements [unit] "vx_double" double.prototype := trivial

@[verified_extern double.spec] def double := double.prototype

end Examples.Double
```

The unit includes a header next to the Lean file:

```cFile "c/examples/Examples/double.h" (name := "double.h")
/* `Examples.Double`'s inline unit includes this file by a quoted include, which the facet resolves
   relative to the module's source directory. */
#define VX_DOUBLE(x) ((x) + (x))
```

```lean -show
open Examples.Double
```

The example has four declarations:

 1. the _prototype_, an ordinary Lean function that says what {name}`double` means;
 2. the _unit_, C source written inline and frozen into a Lean value by `inline_c`;
 3. the _spec_, a theorem that the C function `vx_double` of the unit computes the prototype;
 4. the _attribute_, which defines {name}`double` as the prototype and binds `vx_double` as its
    compiled code.

The kernel sees {lean}`double = double.prototype`.
The compiled program calls `vx_double`, which the build compiles with clang from the frozen bytes
of the unit.
A unit can also be a C file next to the Lean file, frozen with `include_c "f.c"`.

*The proof is a placeholder.*
Here {name}`LeanFFI.LeanCImplements` is a stand-in that states nothing, so `trivial` proves it.
It will be replaced when
[lean-ffi-proofs](https://github.com/kim-em/lean-ffi-proofs) publishes `LeanCImplements` and
[lean-verified-c-compiler](https://github.com/kim-em/lean-verified-c-compiler) publishes its
C-level `CImplements`.
Until then this example checks the plumbing, not the C.
This manual tracks a draft of the C backend.

# The consumer's lakefile

The `verified_extern.o` facet compiles each module's frozen unit with clang.
A package that binds C requires `verified_extern_c`, and adds the facet to the native facets of
each library whose modules bind C:

```fileListing "lakefile.lean"
open Lake DSL System

module_data verified_extern.o : FilePath

lean_lib MyLib where
  nativeFacets := fun shouldExport =>
    #[if shouldExport then Module.oExportFacet else Module.oFacet, `module.verified_extern.o]
```

This manual's own lakefile does the same for the library of its chapters.
# The `clang` and `lvcc` levels

The attribute takes a compiler, which sets the level of the binding.
The default is `clang`, as in the first example.
The other level is `lvcc`:

```lean -show
namespace Manual.FirstExample.Lvcc

def double.prototype (x : UInt64) : UInt64 := x + x

def unit : CFrontend.FrozenUnit := inline_c r#"
#include <stdint.h>

uint64_t vx_double(uint64_t x) { return x + x; }
"#

theorem double.spec : LeanFFI.LeanCImplements [unit] "vx_double" double.prototype := trivial
```

```lean +error
@[verified_extern (compiler := lvcc) double.spec] def double := double.prototype
```

```lean -show
end Manual.FirstExample.Lvcc
```

*`lvcc` is planned (milestone 8), not available*: the draft backend refuses it, as shown.

The proof is the same at both levels: `LeanCImplements`, a statement about the frozen C unit in
`lean-verified-c-compiler`'s C semantics.
The levels differ in how the object is built and how far the guarantee reaches:

 * at `clang`, the build compiles the unit with the toolchain's clang at pinned flags, and its
   output is trusted to do what the C does;
 * at `lvcc`, the build compiles the unit with `lean-cc`, `lean-verified-c-compiler`'s verified
   compiler, and the image check carries the proof to the bytes of the linked program.

:::table +header
*
  * Trusted
  * `clang`
  * `lvcc`
*
  * clang at the pinned flags, on a program the proof shows free of undefined behaviour
  * yes
  * no
*
  * the C semantics agreeing with clang's x86-64 target (sizes, alignment,
    implementation-defined behaviour)
  * yes
  * no
*
  * clang reading the program that the frontend elaborated
  * yes
  * no
*
  * `lean-verified-c-compiler`'s trusted base, the loader and `lld`
  * no
  * yes
:::
