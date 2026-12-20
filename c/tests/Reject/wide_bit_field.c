/* MUST FAIL (Reject.WideBitField): a bit-field of a type wider than `int`, of a narrower width:
   for lean-c-frontend (as for GCC) `v.x + 1` is computed at 40 bits, for clang at 64. */
#include <stdint.h>

struct wide { unsigned long x : 40; };

uint64_t vx_reject_wide_bit_field(uint64_t x) {
  struct wide v = { .x = x };
  return v.x + 1;
}
