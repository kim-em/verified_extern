/* MUST BUILD (Accept.MacroParams): its manifest, params.json, defines function-like macros with
   several parameters, `VX_ADD(x,y)` and `VX_PICK( a ,b,  c )`, which lean-c-frontend's set writes
   `VX_ADD(x, y)` and clang's `-dM` `VX_ADD(x,y)`: one definition. */
#include <stdint.h>

uint64_t vx_accept_macro_params(uint64_t x) { return VX_PICK(0, VX_ADD(x, 2), 1); }
