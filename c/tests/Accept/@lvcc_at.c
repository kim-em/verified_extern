/* Accept.LvccAt: an `lvcc` unit whose file name begins with `@` (a response file, were it passed
   bare to lean-cc), calling builtins of `lvccBuiltins`. */
#include <stdint.h>

uint64_t vx_accept_lvcc_at(uint64_t x) {
  return (uint64_t)__builtin_popcountl(x) + __builtin_bswap64(x);
}
