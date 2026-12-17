/* RejectLvcc.BuiltinLabel: a label named as an allowed builtin, which both compilers accept. */
#include <stdint.h>

uint64_t vx_reject_lvcc_builtin_label(uint64_t x) {
  if (x == 0) goto __builtin_popcount;
  return x;
__builtin_popcount:
  return 1;
}
