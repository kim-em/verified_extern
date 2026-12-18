/* lean-c-frontend refuses it (scripts/c-backend.sh): `_Generic` of an `unsigned int` bit-field of
   width 8, which is an `unsigned char` to GCC and the frontend and an `unsigned int` to clang. The
   C backend's manifests reject `bit-field-type`. */
#include <stdint.h>

struct narrow { unsigned int x : 8; };

uint64_t vx_reject_bit_field_generic(uint64_t x) {
  struct narrow v = { .x = 1 };
  return x + _Generic(v.x, unsigned char: 1, default: 0);
}
