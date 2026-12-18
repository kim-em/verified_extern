/* SipHash-1-3 of one 64-bit word `m` under the key (k0, k1): one compression round per block,
   three finalization rounds, as `Examples.SipHash.siphash13.prototype`. */
#include <stdint.h>

static uint64_t rotl(uint64_t x, int b) { return (x << b) | (x >> (64 - b)); }

#define ROUND                                                                    \
  do {                                                                           \
    v0 += v1; v1 = rotl(v1, 13); v1 ^= v0; v0 = rotl(v0, 32);                    \
    v2 += v3; v3 = rotl(v3, 16); v3 ^= v2;                                       \
    v0 += v3; v3 = rotl(v3, 21); v3 ^= v0;                                       \
    v2 += v1; v1 = rotl(v1, 17); v1 ^= v2; v2 = rotl(v2, 32);                    \
  } while (0)

uint64_t vx_siphash13(uint64_t k0, uint64_t k1, uint64_t m) {
  uint64_t v0 = k0 ^ 0x736f6d6570736575ULL, v1 = k1 ^ 0x646f72616e646f6dULL;
  uint64_t v2 = k0 ^ 0x6c7967656e657261ULL, v3 = k1 ^ 0x7465646279746573ULL;
  v3 ^= m; ROUND; v0 ^= m;
  uint64_t b = (uint64_t)8 << 56;
  v3 ^= b; ROUND; v0 ^= b;
  v2 ^= 0xff; ROUND; ROUND; ROUND;
  return v0 ^ v1 ^ v2 ^ v3;
}
