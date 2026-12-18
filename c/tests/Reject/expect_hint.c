/* MUST FAIL (Reject.ExpectHint): `__builtin_expect` with a hint that has a side effect, which clang
   evaluates and lean-c-frontend drops. */
#include <stdint.h>

static long hits;

uint64_t vx_reject_expect_hint(uint64_t x) {
  long y = __builtin_expect((long)x, hits++);
  return (uint64_t)(y + hits);
}
