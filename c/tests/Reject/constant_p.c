/* MUST FAIL (Reject.ConstantP): a `clang` unit calling `__builtin_constant_p`, which is 1 for clang
   at -O2 and 0 for lean-c-frontend. */
#include <stdint.h>

static const int seven = 7;

uint64_t vx_reject_constant_p(uint64_t x) { return x + (uint64_t)__builtin_constant_p(seven); }
