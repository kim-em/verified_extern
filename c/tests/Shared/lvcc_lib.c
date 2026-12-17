/* Shared.LvccLib: an `lvcc` unit, in a library that is linked as a shared library. */
#include <stdint.h>

uint64_t vx_shared_lvcc(uint64_t x) { return x + 1; }
