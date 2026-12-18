/* MUST FAIL (Reject.Ucn): an identifier spelled with a universal character name. */
#include <stdint.h>

uint64_t vx_reject_ucn(uint64_t x) { uint64_t \u03b1 = x; return \u03b1; }
