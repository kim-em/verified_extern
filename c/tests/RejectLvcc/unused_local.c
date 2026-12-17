/* RejectLvcc.UnusedLocal: an unused local, which lean-cc compiles without a diagnostic and the
   clang gate refuses (`-Werror,-Wunused-variable`). */
#include <stdint.h>

uint64_t vx_reject_lvcc_unused_local(uint64_t x) {
  uint64_t unused = x;
  return x;
}
