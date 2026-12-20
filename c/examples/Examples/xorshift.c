/* One step of Marsaglia's xorshift64, as `Examples.Xorshift.xorshift64.prototype`. */
#include <stdint.h>
#include "xorshift_shifts.h"

uint64_t vx_xorshift64(uint64_t x) {
  x ^= x << XORSHIFT_A;
  x ^= x >> XORSHIFT_B;
  x ^= x << XORSHIFT_C;
  return x;
}
