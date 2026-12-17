/* FNV-1a (64-bit) of the eight bytes of `w`, least significant first, as
   `Examples.Fnv1a.fnv1a.prototype`. */
#include <stdint.h>

uint64_t vx_fnv1a_word(uint64_t w) {
  uint64_t h = 0xcbf29ce484222325ULL;
  for (int i = 0; i < 8; i++) {
    h ^= (w >> (8 * i)) & 0xff;
    h *= 0x100000001b3ULL;
  }
  return h;
}
