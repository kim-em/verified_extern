/* MUST BUILD (Accept.Expect): `__builtin_expect` with a literal hint, its first argument holding a
   comma in the middle operand of `?:`. */
#include <stdint.h>

uint64_t vx_accept_expect(uint64_t x) {
  return (uint64_t)__builtin_expect(x > 1 ? (void)0, (long)x : 0L, 1);
}
