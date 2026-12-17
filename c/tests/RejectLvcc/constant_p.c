/* An `lvcc` unit calling `__builtin_constant_p` (RejectLvcc.ConstantP): 1 for clang at -O2, 0 for
   lean-cc. */
#include <stdint.h>

static const int seven = 7;

uint64_t vx_reject_lvcc_constant_p(uint64_t x) { return x + (uint64_t)__builtin_constant_p(seven); }
